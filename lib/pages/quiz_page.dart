import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/festival_quiz.dart';
import '../core/quiz_ocr.dart';
import '../core/step_meta.dart';
import '../core/tiku_search.dart';
import '../core/window_ocr.dart';
import '../models/quiz.dart';
import '../state/app_controller.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/buttons.dart';
import '../widgets/modal_shell.dart';
import '../widgets/text_fields.dart';

const List<String> _sampleQueries = ['七绝圣手', '空山不见人', '李白'];
const String _sourceHost = 'xyq.163.com/tools';

class QuizPage extends StatefulWidget {
  final AppController controller;
  final TikuSearchService? searchService;
  final FestivalQuizService? festivalService;
  final Duration watchInterval;

  const QuizPage({
    super.key,
    required this.controller,
    this.searchService,
    this.festivalService,
    this.watchInterval = const Duration(milliseconds: 900),
  });

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  late final TikuSearchService _service = widget.searchService ?? TikuSearchService();
  late final FestivalQuizService _festivalService = widget.festivalService ?? FestivalQuizService();
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  QuizBank _bank = QuizBank.keju;
  int _bankLoadToken = 0;
  bool _bankLoading = false;
  String? _bankError;
  QuizBankSummary? _bankSummary;

  String _category = '';
  int _searchSeq = 0;
  bool _searching = false;
  bool _queryInvalid = false;
  QuizSearchOutcome? _outcome;
  Timer? _searchDebounce;
  static const Duration _autoSearchDelay = Duration(milliseconds: 350);

  int _watchToken = 0;
  DesktopWindow? _target;
  bool _watching = false;
  bool _pickingWindow = false;
  String? _autoCandidate;
  String? _autoSignature;
  QuizHit? _autoHit;
  String? _autoIconAsset;
  String? _autoMatchNote;
  String? _autoNotice;
  String _autoStatus = '';

  @override
  void dispose() {
    _watchToken++;
    _bankLoadToken++;
    _searchSeq++;
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /* ---------------------------------------------------------------- */
  /* 题库切换                                                          */
  /* ---------------------------------------------------------------- */

  void _selectBank(QuizBank next) {
    if (_bank == next) return;
    _watchToken++;
    setState(() {
      _bank = next;
      _watching = false;
      _pickingWindow = false;
      _resetAuto();
      _bankSummary = null;
      _bankError = null;
      _bankLoading = false;
    });
    if (!next.supportsSearch) {
      unawaited(_ensureBankLoaded(next));
    }
  }

  Future<void> _ensureBankLoaded(QuizBank bank) async {
    if (bank == QuizBank.keju) return;
    final token = ++_bankLoadToken;
    if (_bank != bank) return;
    setState(() {
      _bankLoading = true;
      _bankError = null;
    });
    try {
      final summary = await _festivalService.loadBank(bank);
      if (!mounted || token != _bankLoadToken || _bank != bank) return;
      setState(() {
        _bankLoading = false;
        _bankSummary = summary;
      });
    } catch (_) {
      if (!mounted || token != _bankLoadToken || _bank != bank) return;
      setState(() {
        _bankLoading = false;
        _bankError = '本地题库载入失败，请重新打开应用后再试。';
      });
    }
  }

  /* ---------------------------------------------------------------- */
  /* 手动查询                                                          */
  /* ---------------------------------------------------------------- */

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    final query = value.trim();
    _searchSeq++;
    if (query.isEmpty) {
      setState(() {
        _searching = false;
        _outcome = null;
        _queryInvalid = false;
      });
      return;
    }
    setState(() => _searching = true);
    _searchDebounce = Timer(_autoSearchDelay, _submitSearch);
  }

  Future<void> _submitSearch([String? keyword]) async {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    if (keyword != null) {
      _searchCtrl.text = keyword;
      _searchCtrl.selection = TextSelection.collapsed(offset: keyword.length);
    }
    final query = _searchCtrl.text.trim();
    final seq = ++_searchSeq;
    if (query.isEmpty || normalizeQuizText(query).isEmpty) {
      setState(() {
        _searching = false;
        _outcome = null;
        _queryInvalid = query.isNotEmpty;
      });
      return;
    }
    setState(() {
      _searching = true;
      _queryInvalid = false;
    });
    final outcome = await _service.search(query, category: _category);
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _searching = false;
      _outcome = outcome;
    });
  }

  void _selectCategory(String next) {
    if (_category == next) return;
    setState(() => _category = next);
    if (_searchCtrl.text.trim().isNotEmpty) {
      _submitSearch();
    }
  }

  /* ---------------------------------------------------------------- */
  /* 自动搜索                                                          */
  /* ---------------------------------------------------------------- */

  void _resetAuto() {
    _autoCandidate = null;
    _autoSignature = null;
    _autoHit = null;
    _autoIconAsset = null;
    _autoMatchNote = null;
    _autoNotice = null;
    _autoStatus = '';
  }

  void _openPicker() {
    _watchToken++;
    setState(() {
      _watching = false;
      _pickingWindow = true;
      _resetAuto();
    });
  }

  void _stopWatching() {
    _watchToken++;
    setState(() {
      _watching = false;
      _resetAuto();
    });
  }

  Future<void> _startWatching(DesktopWindow window) async {
    final token = ++_watchToken;
    if (!_bank.supportsSearch && _bankSummary == null && !_bankLoading) {
      unawaited(_ensureBankLoaded(_bank));
    }
    setState(() {
      _target = window;
      _watching = true;
      _pickingWindow = false;
      _resetAuto();
      _autoStatus = '正在识别窗口内容…';
    });
    while (mounted && _watching && token == _watchToken) {
      await _watchOnce(token, window);
      if (!mounted || !_watching || token != _watchToken) break;
      await Future<void>.delayed(widget.watchInterval);
    }
  }

  void _applyCaptureFailure() {
    setState(() {
      _autoSignature = null;
      _autoHit = null;
      _autoIconAsset = null;
      _autoMatchNote = null;
      _autoStatus = '截屏识别失败';
      _autoNotice = defaultTargetPlatform == TargetPlatform.windows
          ? '无法读取所选窗口画面，请确认窗口没有被最小化或移出屏幕。'
          : '无法读取所选窗口画面，请确认已允许「屏幕录制」权限，且窗口没有被最小化。';
    });
  }

  Future<void> _watchOnce(int token, DesktopWindow window) async {
    if (_bank.supportsSearch) {
      await _watchKejuOnce(token, window);
    } else {
      await _watchFestivalOnce(token, window);
    }
  }

  Future<void> _watchKejuOnce(int token, DesktopWindow window) async {
    final snapshot = await WindowOcr.captureAndRecognize(window.id);
    if (!mounted || token != _watchToken || !_watching) return;
    if (snapshot == null) {
      _applyCaptureFailure();
      return;
    }
    final candidates = extractQuestionCandidates(snapshot);
    if (candidates.isEmpty) {
      if (_autoHit == null) {
        setState(() {
          _autoStatus = '等待识别到题目…';
          _autoNotice = null;
        });
      }
      return;
    }
    final primary = candidates.first.text;
    final signature = normalizeQuizText(primary);
    if (signature.isEmpty || signature == _autoSignature) return;
    _autoSignature = signature;
    setState(() {
      _autoCandidate = primary;
      _autoStatus = '已识别题目，正在搜索答案…';
      _autoNotice = null;
    });

    QuizSearchOutcome? resolved;
    String matchedCandidate = primary;
    for (final candidate in candidates) {
      if (!mounted || token != _watchToken || !_watching) return;
      final result = await _service.search(candidate.text, category: '');
      if (result.hits.isNotEmpty) {
        resolved = result;
        matchedCandidate = candidate.text;
        break;
      }
      resolved ??= result;
    }
    if (!mounted || token != _watchToken || !_watching) return;
    setState(() {
      _autoCandidate = matchedCandidate;
      if (resolved != null && resolved.hits.isNotEmpty) {
        _autoHit = resolved.top;
        _autoIconAsset = null;
        _autoMatchNote = null;
        _autoStatus = '已找到匹配答案';
        _autoNotice = null;
      } else if (resolved?.error != null) {
        _autoHit = null;
        _autoIconAsset = null;
        _autoMatchNote = null;
        _autoStatus = '搜索失败';
        _autoNotice = resolved!.error;
      } else {
        _autoHit = null;
        _autoIconAsset = null;
        _autoMatchNote = null;
        _autoStatus = '题库中未找到匹配题目';
        _autoNotice = '可尝试手动输入关键词查询。';
      }
    });
  }

  Future<void> _watchFestivalOnce(int token, DesktopWindow window) async {
    final bank = _bank;
    final capture = bank == QuizBank.teacher
        ? await WindowOcr.captureWindow(window.id, needImage: true)
        : await WindowOcr.captureWindow(window.id);
    if (!mounted || token != _watchToken || !_watching) return;
    if (capture == null) {
      _applyCaptureFailure();
      return;
    }
    final snapshot = capture.snapshot;
    final signature = festivalSignature(snapshot);
    if (signature.isEmpty) {
      if (_autoHit == null) {
        setState(() {
          _autoCandidate = null;
          _autoStatus = '等待识别到题目…';
          _autoNotice = null;
        });
      }
      return;
    }
    final preview = festivalPreviewText(snapshot);
    final signatureKey = '${bank.name}|$signature';
    final changed = signatureKey != _autoSignature;
    // 教师节「看图说话」的选项名称可能连续两题相同，只有图标不同，因此每帧都重新匹配。
    final alwaysResolve = bank == QuizBank.teacher;
    if (!alwaysResolve && !changed) return;
    _autoSignature = signatureKey;
    if (changed) {
      setState(() {
        _autoCandidate = preview;
        _autoStatus = '已识别题目，正在匹配答案…';
        _autoNotice = null;
      });
    }

    final result = await _festivalService.resolve(bank, snapshot, image: capture.image);
    if (!mounted || token != _watchToken || !_watching) return;
    setState(() {
      _autoCandidate = result.recognized ?? preview ?? _autoCandidate;
      if (result.hasAnswer) {
        _autoHit = result.hit;
        _autoIconAsset = result.iconAsset;
        _autoMatchNote = result.matchNote;
        _autoStatus = '已找到匹配答案';
        _autoNotice = null;
      } else {
        _autoHit = null;
        _autoIconAsset = null;
        _autoMatchNote = null;
        _autoStatus = '题库中未找到匹配题目';
        _autoNotice = result.notice;
      }
    });
  }

  /* ---------------------------------------------------------------- */
  /* 布局                                                              */
  /* ---------------------------------------------------------------- */

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(34, 20, 34, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildBreadcrumb(),
                  _buildTitleRow(),
                  _buildBankSelector(),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _bank.supportsSearch
                            ? _buildSearchColumn()
                            : _buildFestivalPanel(),
                      ),
                      const SizedBox(width: 18),
                      SizedBox(width: 384, child: _buildAutoCard()),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_pickingWindow)
          Positioned.fill(
            child: _WindowPickerDialog(
              onClose: () => setState(() => _pickingWindow = false),
              onStart: _startWatching,
            ),
          ),
      ],
    );
  }

  Widget _buildBreadcrumb() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Transform.translate(
            offset: const Offset(-7, 0),
            child: HoverBuilder(
              onTap: widget.controller.backToHome,
              builder: (context, hovered) => AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: hovered ? const Color(0x0F1B1C19) : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_back_rounded, size: 14, color: hovered ? T.ink : T.ink3),
                    const SizedBox(width: 5),
                    Text(
                      '工具箱',
                      style: T.sans(
                        size: 12.5,
                        weight: FontWeight.w600,
                        color: hovered ? T.ink : T.ink3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded, size: 14, color: T.muted2),
          const SizedBox(width: 4),
          Text('梦幻答题器', style: T.sans(size: 12.5, weight: FontWeight.w500, color: T.ink3)),
        ],
      ),
    );
  }

  Widget _buildTitleRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Eyebrow('TOOL 02 · QUIZ'),
                ),
                Text(
                  '梦幻答题器',
                  style: T.sans(
                    size: 28,
                    weight: FontWeight.w700,
                    color: T.ink,
                    height: 1.2,
                    letterSpacing: -0.62,
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Text(
                    '支持科举会试、教师节、元宵节官方题库；科举会试可手动搜索，教师节与元宵节仅支持窗口检测自动答题。',
                    style: T.sans(size: 13, color: T.muted, height: 1.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: T.lineStrong),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.verified_outlined, size: 15, color: T.green),
                const SizedBox(width: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('官方题库', style: T.sans(size: 11.5, weight: FontWeight.w700, color: T.ink2)),
                    Text(_sourceHost, style: T.mono(size: 10, weight: FontWeight.w500, color: T.muted)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBankSelector() {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: T.lineStrong),
      ),
      child: Row(
        children: [
          for (var i = 0; i < QuizBank.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: _BankTab(
                bank: QuizBank.values[i],
                selected: _bank == QuizBank.values[i],
                onTap: () => _selectBank(QuizBank.values[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFestivalPanel() {
    final isTeacher = _bank == QuizBank.teacher;
    final summary = _bankSummary;
    final supported = WindowOcr.supported;
    return Container(
      constraints: const BoxConstraints(minHeight: 392),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        boxShadow: const [
          BoxShadow(color: Color(0x4D1B1C19), blurRadius: 44, offset: Offset(0, 20), spreadRadius: -32),
          ...T.shadowSm,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                icon: isTeacher ? Icons.celebration_outlined : Icons.lightbulb_outline_rounded,
                tone: Tone.accent,
                size: 38,
                iconSize: 19,
                radius: 11,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isTeacher ? '教师节题库' : '元宵节题库',
                      style: T.sans(size: 16, weight: FontWeight.w700, color: T.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isTeacher ? '官方「看图说话」与「谁是学霸」题库' : '官方「元宵灯谜」题库',
                      style: T.sans(size: 11.5, color: T.muted),
                    ),
                  ],
                ),
              ),
              const ChipTag('仅自动答题', accent: true),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            isTeacher
                ? '教师节答题包含「看图说话」与「谁是学霸」两种题型：看图说话会识别题目上的技能图标并在四个选项中匹配正确技能；谁是学霸会直接判断题目表述的正确与错误。'
                : '元宵节答题为灯谜题型：自动识别窗口中的灯谜题目，在内置官方灯谜题库中匹配并显示答案。',
            style: T.sans(size: 12.5, color: T.ink3, height: 1.6),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (_bankLoading)
                Text('正在载入本地题库…', style: T.sans(size: 12, color: T.muted))
              else if (_bankError != null)
                Text(_bankError!, style: T.sans(size: 12, weight: FontWeight.w600, color: T.amber))
              else if (isTeacher && summary != null) ...[
                ChipTag('看图说话 ${summary.skillCount} 个技能图标'),
                ChipTag('谁是学霸 ${summary.questionCount} 道题'),
              ] else if (!isTeacher && summary != null)
                ChipTag('元宵灯谜 ${summary.questionCount} 道题'),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: T.surfaceSoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: T.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_awesome_rounded, size: 14, color: T.accentDeep),
                    const SizedBox(width: 6),
                    Text('如何自动答题', style: T.sans(size: 12.5, weight: FontWeight.w700, color: T.ink2)),
                  ],
                ),
                const SizedBox(height: 10),
                _StepLine(
                  '1',
                  isTeacher
                      ? '打开游戏并进入教师节「知识老人」答题界面（看图说话或谁是学霸均可）。'
                      : '打开游戏并进入元宵节「灯谜老人」答题界面。',
                ),
                const SizedBox(height: 8),
                const _StepLine('2', '在右侧点击「选择答题窗口」，选中游戏窗口后点击「开始监视」。'),
                const SizedBox(height: 8),
                const _StepLine('3', '题目出现后会自动识别并展示答案；仅展示答案，不会自动点击或操作游戏。'),
              ],
            ),
          ),
          if (!supported) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: T.amberSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x3397631A)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.desktop_windows_outlined, size: 15, color: T.amber),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '该题库不支持关键词搜索，且自动截屏识别仅支持 macOS 与 Windows 桌面版。',
                      style: T.sans(size: 12, color: T.ink3, height: 1.55),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /* ---------------------------------------------------------------- */
  /* 左列：手动模糊查询                                                */
  /* ---------------------------------------------------------------- */

  Widget _buildSearchColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSearchBar(),
        const SizedBox(height: 12),
        _buildResultsPanel(),
      ],
    );
  }

  Widget _buildSearchBar() {
    final canSearch = !_searching && _searchCtrl.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        boxShadow: const [
          BoxShadow(color: Color(0x4D1B1C19), blurRadius: 44, offset: Offset(0, 20), spreadRadius: -32),
          ...T.shadowSm,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  controller: _searchCtrl,
                  focusNode: _searchFocus,
                  height: 42,
                  hintText: '输入题目关键词，如「七绝圣手」，自动搜索',
                  prefix: const Icon(Icons.search_rounded, size: 17, color: T.muted),
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) => _submitSearch(),
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: '搜索',
                variant: BtnVariant.accent,
                height: 42,
                width: 96,
                onPressed: canSearch ? () => _submitSearch() : null,
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _CategoryChip(
                  label: '全部',
                  selected: _category.isEmpty,
                  onTap: () => _selectCategory(''),
                ),
                for (final channel in quizChannels) ...[
                  const SizedBox(width: 6),
                  _CategoryChip(
                    label: channel,
                    selected: _category == channel,
                    onTap: () => _selectCategory(channel),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsPanel() {
    final outcome = _outcome;
    final hits = outcome?.hits ?? const <QuizHit>[];
    final showCount = !_searching && outcome != null && outcome.error == null;
    return Container(
      constraints: const BoxConstraints(minHeight: 392),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        boxShadow: const [
          BoxShadow(color: Color(0x4D1B1C19), blurRadius: 44, offset: Offset(0, 20), spreadRadius: -32),
          ...T.shadowSm,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('查询结果', style: T.sans(size: 13, weight: FontWeight.w700, color: T.ink2)),
              if (showCount) ...[
                const SizedBox(width: 8),
                Text('${hits.length} 条', style: T.mono(size: 11, weight: FontWeight.w600, color: T.muted2)),
              ],
              const Spacer(),
              if (showCount && hits.isNotEmpty)
                outcome.fuzzy ? const ChipTag('模糊匹配', accent: true) : const ChipTag('精确匹配', accent: true),
            ],
          ),
          const SizedBox(height: 12),
          _buildResultBody(outcome, hits),
        ],
      ),
    );
  }

  Widget _buildResultBody(QuizSearchOutcome? outcome, List<QuizHit> hits) {
    if (_searching) return const _SearchLoading();
    if (_queryInvalid) {
      return const _StateHint(
        icon: Icons.help_outline_rounded,
        title: '请输入文字关键词',
        body: '题目关键词需要包含汉字或字母，例如「七绝圣手」。',
      );
    }
    if (outcome == null) {
      return _SearchIdle(onPick: _submitSearch);
    }
    if (outcome.error != null) {
      return _StateHint(
        icon: Icons.cloud_off_rounded,
        title: '搜索失败',
        body: outcome.error!,
        action: AppButton(
          label: '重试',
          variant: BtnVariant.secondary,
          height: 34,
          leading: const Icon(Icons.refresh_rounded, size: 14, color: T.ink2),
          onPressed: () => _submitSearch(),
        ),
      );
    }
    if (hits.isEmpty) {
      return _StateHint(
        icon: Icons.search_off_rounded,
        title: '没有找到相关题目',
        body: _category.isEmpty
            ? '试试缩短关键词，只输入题目中最关键的 2–4 个字；个别错别字也会自动做模糊匹配。'
            : '当前分类「$_category」下没有结果，可切换到「全部」再试。',
      );
    }
    return Column(
      children: [
        for (var i = 0; i < hits.length; i++)
          _ResultCard(hit: hits[i], index: i, query: outcome.query),
      ],
    );
  }

  /* ---------------------------------------------------------------- */
  /* 右列：自动搜索                                                    */
  /* ---------------------------------------------------------------- */

  Widget _buildAutoCard() {
    final supported = WindowOcr.supported;
    final target = _target;
    final isKeju = _bank.supportsSearch;
    final isTeacher = _bank == QuizBank.teacher;
    final title = isKeju ? '自动搜索' : '自动答题';
    final subtitle = isKeju
        ? '选择答题窗口，截屏识别题目'
        : isTeacher
            ? '截屏识别看图说话 / 谁是学霸'
            : '截屏识别元宵灯谜题目';
    final description = isKeju
        ? '选择需要答题的窗口，答题时会自动截屏并搜索题目和答案。'
        : isTeacher
            ? '选择游戏窗口后，答题时会自动截屏识别题目；「看图说话」通过图标匹配给出技能名称，「谁是学霸」直接给出正确或错误。'
            : '选择游戏窗口后，答题时会自动截屏识别灯谜并在官方题库中匹配答案。';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        boxShadow: const [
          BoxShadow(color: Color(0x4D1B1C19), blurRadius: 44, offset: Offset(0, 20), spreadRadius: -32),
          ...T.shadowSm,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBadge(
                icon: Icons.center_focus_strong_rounded,
                tone: Tone.accent,
                size: 36,
                iconSize: 18,
                radius: 10,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: T.sans(size: 15, weight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: T.sans(size: 11.5, color: T.muted)),
                  ],
                ),
              ),
              if (_watching) const BadgeLive('监视中') else const BadgeSoft('未启动', dim: true),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            description,
            style: T.sans(size: 12.5, color: T.ink3, height: 1.6),
          ),
          const SizedBox(height: 12),
          if (!supported)
            _UnsupportedAutoPanel(canSearch: isKeju)
          else if (_watching && target != null) ...[
            _TargetSummary(window: target, onChange: _openPicker),
            const SizedBox(height: 12),
            ..._buildAutoLive(),
          ] else
            _TargetSetup(window: target, onPick: _openPicker, onStart: _startWatching),
          const SizedBox(height: 14),
          _UsageNote(
            autoOnly: !isKeju,
            teacher: isTeacher,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildAutoLive() {
    final topHit = _autoHit;
    return [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: T.surfaceSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: T.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: T.accent,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: T.accent.withValues(alpha: 0.28), spreadRadius: 3)],
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _autoStatus.isEmpty ? '正在识别窗口内容…' : _autoStatus,
                    style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink2),
                  ),
                  if (_autoCandidate != null && _autoCandidate!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      '识别到：${_autoCandidate!}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: T.sans(size: 11.5, color: T.ink3, height: 1.45),
                    ),
                  ],
                  if (_autoNotice != null) ...[
                    const SizedBox(height: 4),
                    Text(_autoNotice!, style: T.sans(size: 11.5, color: T.amber, height: 1.5)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (topHit != null)
        _AutoAnswerCard(hit: topHit, iconAsset: _autoIconAsset, matchNote: _autoMatchNote)
      else
        Container(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
          decoration: BoxDecoration(
            color: T.surfaceSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: T.line),
          ),
          child: Column(
            children: [
              const Icon(Icons.travel_explore_rounded, size: 24, color: T.muted2),
              const SizedBox(height: 8),
              Text('等待识别到题目…', style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink3)),
              const SizedBox(height: 4),
              Text(
                '保持答题窗口可见，题目出现后会自动给出答案。',
                textAlign: TextAlign.center,
                style: T.sans(size: 11.5, color: T.muted, height: 1.5),
              ),
            ],
          ),
        ),
      const SizedBox(height: 12),
      AppButton(
        label: '停止监视',
        variant: BtnVariant.secondary,
        height: 38,
        leading: const Icon(Icons.stop_rounded, size: 16, color: T.ink3),
        onPressed: _stopWatching,
      ),
    ];
  }
}

/* ------------------------------------------------------------------ */
/* 子组件                                                              */
/* ------------------------------------------------------------------ */

class _BankTab extends StatelessWidget {
  final QuizBank bank;
  final bool selected;
  final VoidCallback onTap;
  const _BankTab({required this.bank, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final icon = switch (bank) {
      QuizBank.keju => Icons.quiz_outlined,
      QuizBank.teacher => Icons.celebration_outlined,
      QuizBank.yuanxiao => Icons.lightbulb_outline_rounded,
    };
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? T.ink : (hovered ? const Color(0x0F1B1C19) : Colors.transparent),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: selected ? T.bone : T.ink3),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bank.label,
                    style: T.sans(
                      size: 13,
                      weight: FontWeight.w700,
                      color: selected ? T.bone : T.ink2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    bank.selectorHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.sans(
                      size: 10.5,
                      color: selected ? T.bone.withValues(alpha: 0.72) : T.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _CategoryChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? T.ink : (hovered ? const Color(0x0F1B1C19) : Colors.transparent),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? T.ink : T.lineStrong),
        ),
        child: Text(
          label,
          style: T.sans(
            size: 12,
            weight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? T.bone : T.ink3,
          ),
        ),
      ),
    );
  }
}

class _SampleChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _SampleChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: hovered ? T.accentSoft : T.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: hovered ? T.accent : T.lineStrong),
        ),
        child: Text(
          label,
          style: T.sans(size: 12, weight: FontWeight.w600, color: hovered ? T.accentDeep : T.ink3),
        ),
      ),
    );
  }
}

class _StateHint extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;
  const _StateHint({required this.icon, required this.title, required this.body, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: T.surfaceSink, borderRadius: BorderRadius.circular(14)),
            alignment: Alignment.center,
            child: Icon(icon, size: 22, color: T.muted),
          ),
          const SizedBox(height: 12),
          Text(title, style: T.sans(size: 14, weight: FontWeight.w700, color: T.ink2)),
          const SizedBox(height: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              body,
              textAlign: TextAlign.center,
              style: T.sans(size: 12.5, color: T.muted, height: 1.6),
            ),
          ),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

class _SearchIdle extends StatelessWidget {
  final ValueChanged<String> onPick;
  const _SearchIdle({required this.onPick});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: T.accentSoft, borderRadius: BorderRadius.circular(14)),
            alignment: Alignment.center,
            child: const Icon(Icons.quiz_outlined, size: 23, color: T.accentDeep),
          ),
          const SizedBox(height: 12),
          Text('输入关键词开始查题', style: T.sans(size: 14.5, weight: FontWeight.w700, color: T.ink2)),
          const SizedBox(height: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Text(
              '支持题目片段、诗句和人物等关键词；官方接口只做原文匹配，这里会先精确查询，再用字词相似度做模糊匹配。',
              textAlign: TextAlign.center,
              style: T.sans(size: 12.5, color: T.muted, height: 1.6),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 7,
            runSpacing: 7,
            children: [
              Text('试试：', style: T.sans(size: 12, color: T.muted)),
              for (final sample in _sampleQueries) _SampleChip(label: sample, onTap: () => onPick(sample)),
            ],
          ),
        ],
      ),
    );
  }
}

class _SearchLoading extends StatelessWidget {
  const _SearchLoading();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(
        children: [
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2, color: T.accent),
          ),
          const SizedBox(height: 12),
          Text('正在搜索官方题库…', style: T.sans(size: 12.5, color: T.muted)),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final QuizHit hit;
  final String query;
  final int index;
  const _ResultCard({required this.hit, required this.query, required this.index});

  @override
  Widget build(BuildContext context) {
    final q = hit.question;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      decoration: BoxDecoration(
        color: index == 0 ? T.accentTint : T.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: index == 0 ? const Color(0x33E24B2A) : T.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (index == 0) const ChipTag('最佳匹配', accent: true) else ChipTag('候选 ${index + 1}'),
              const SizedBox(width: 6),
              if (q.category.isNotEmpty) ChipTag(q.category),
              const Spacer(),
              if (!hit.direct) ...[
                const Icon(Icons.auto_fix_high_rounded, size: 12, color: T.muted),
                const SizedBox(width: 4),
                Text(
                  '模糊匹配 ${hit.confidence}%',
                  style: T.mono(size: 10.5, weight: FontWeight.w600, color: T.muted),
                ),
              ],
            ],
          ),
          const SizedBox(height: 9),
          _QueryHighlightedText(
            text: q.question,
            query: hit.direct ? query : '',
            style: T.sans(size: 15, weight: FontWeight.w700, height: 1.45),
          ),
          const SizedBox(height: 10),
          _OptionsGrid(answers: q.answers),
        ],
      ),
    );
  }
}

class _QueryHighlightedText extends StatelessWidget {
  final String text;
  final String query;
  final TextStyle style;
  const _QueryHighlightedText({required this.text, required this.query, required this.style});

  @override
  Widget build(BuildContext context) {
    final needle = query.trim();
    final idx = needle.isEmpty ? -1 : text.indexOf(needle);
    if (idx < 0) return Text(text, style: style);
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: text.substring(0, idx)),
          TextSpan(
            text: needle,
            style: style.copyWith(color: T.accentDeep, backgroundColor: T.accentSoft),
          ),
          TextSpan(text: text.substring(idx + needle.length)),
        ],
      ),
    );
  }
}

class _OptionsGrid extends StatelessWidget {
  final List<String> answers;
  const _OptionsGrid({required this.answers});

  @override
  Widget build(BuildContext context) {
    if (answers.isEmpty) return const SizedBox.shrink();
    const letters = ['A', 'B', 'C', 'D', 'E', 'F'];
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 360;
        final tileWidth = twoColumns ? (constraints.maxWidth - 8) / 2 : constraints.maxWidth;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < answers.length; i++)
              SizedBox(
                width: tileWidth,
                child: _OptionTile(
                  letter: i < letters.length ? letters[i] : '${i + 1}',
                  text: answers[i],
                  correct: i == 0,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _OptionTile extends StatelessWidget {
  final String letter;
  final String text;
  final bool correct;
  const _OptionTile({required this.letter, required this.text, required this.correct});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: correct ? T.accentSoft : T.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: correct ? T.accent : T.line),
      ),
      child: Row(
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: correct ? T.accent : T.surfaceSink,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              letter,
              style: T.mono(
                size: 10.5,
                weight: FontWeight.w700,
                color: correct ? T.bone : T.muted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: T.sans(
                size: 13,
                weight: correct ? FontWeight.w700 : FontWeight.w500,
                color: correct ? T.accentDeep : T.ink3,
                height: 1.35,
              ),
            ),
          ),
          if (correct) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: T.accent, borderRadius: BorderRadius.circular(999)),
              child: Text('答案', style: T.sans(size: 10, weight: FontWeight.w700, color: T.bone)),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnsupportedAutoPanel extends StatelessWidget {
  final bool canSearch;
  const _UnsupportedAutoPanel({this.canSearch = true});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: T.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.desktop_windows_outlined, size: 16, color: T.muted),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              canSearch
                  ? '自动截屏识别仅支持 macOS 与 Windows 桌面版。当前环境可以使用左侧的手动查询与模糊匹配。'
                  : '自动截屏识别仅支持 macOS 与 Windows 桌面版，当前环境无法使用该题库的自动答题。',
              style: T.sans(size: 12, color: T.ink3, height: 1.55),
            ),
          ),
        ],
      ),
    );
  }
}

class _TargetSetup extends StatelessWidget {
  final DesktopWindow? window;
  final VoidCallback onPick;
  final ValueChanged<DesktopWindow> onStart;
  const _TargetSetup({required this.window, required this.onPick, required this.onStart});

  @override
  Widget build(BuildContext context) {
    final w = window;
    if (w == null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: T.surfaceSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: T.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: T.surfaceSink, borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.web_asset_rounded, size: 17, color: T.muted),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '尚未选择答题窗口',
                        style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink2),
                      ),
                      const SizedBox(height: 2),
                      Text('请先打开游戏并进入答题界面', style: T.sans(size: 11.5, color: T.muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppButton(
              label: '选择答题窗口',
              variant: BtnVariant.ink,
              height: 38,
              width: double.infinity,
              leading: const Icon(Icons.picture_in_picture_alt_rounded, size: 15, color: T.bone),
              onPressed: onPick,
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: T.surfaceSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: T.line),
          ),
          child: Row(
            children: [
              const Icon(Icons.web_asset_rounded, size: 16, color: T.ink3),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      w.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink),
                    ),
                    if (_windowMeta(w).isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        _windowMeta(w),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.sans(size: 11, color: T.muted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: '开始监视',
                variant: BtnVariant.accent,
                height: 38,
                leading: const Icon(Icons.play_arrow_rounded, size: 17, color: T.bone),
                onPressed: () => onStart(w),
              ),
            ),
            const SizedBox(width: 8),
            AppButton(
              label: '更换窗口',
              variant: BtnVariant.secondary,
              height: 38,
              onPressed: onPick,
            ),
          ],
        ),
      ],
    );
  }
}

class _TargetSummary extends StatelessWidget {
  final DesktopWindow window;
  final VoidCallback onChange;
  const _TargetSummary({required this.window, required this.onChange});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x33E24B2A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.web_asset_rounded, size: 16, color: T.accentDeep),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  window.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(size: 12.5, weight: FontWeight.w700, color: T.ink),
                ),
                if (_windowMeta(window).isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    _windowMeta(window),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.sans(size: 11, color: T.muted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppButton(
            label: '更换窗口',
            variant: BtnVariant.secondary,
            height: 30,
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            onPressed: onChange,
          ),
        ],
      ),
    );
  }
}

String _windowMeta(DesktopWindow window) =>
    [window.owner.trim(), window.resolutionLabel].where((s) => s.isNotEmpty).join(' · ');

class _AutoAnswerCard extends StatelessWidget {
  final QuizHit hit;
  final String? iconAsset;
  final String? matchNote;
  const _AutoAnswerCard({required this.hit, this.iconAsset, this.matchNote});

  @override
  Widget build(BuildContext context) {
    final q = hit.question;
    final rawAnswer = q.correctAnswer;
    final displayAnswer = rawAnswer == '√'
        ? '√ 正确'
        : rawAnswer == '×'
            ? '× 错误'
            : rawAnswer;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      decoration: BoxDecoration(
        color: T.accentTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x33E24B2A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle_rounded, size: 15, color: T.accent),
              const SizedBox(width: 6),
              Text('正确答案', style: T.sans(size: 12, weight: FontWeight.w700, color: T.accentDeep)),
              const Spacer(),
              if (q.category.isNotEmpty) ChipTag(q.category),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (iconAsset != null) ...[
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x33E24B2A)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    iconAsset!,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => const ColoredBox(
                      color: T.surface,
                      child: Icon(Icons.image_not_supported_outlined, size: 18, color: T.muted),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  displayAnswer,
                  style: T.sans(
                    size: 24,
                    weight: FontWeight.w700,
                    color: T.accentDeep,
                    height: 1.25,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            q.question,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: T.sans(size: 12, color: T.ink3, height: 1.5),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (!hit.direct) ...[
                ChipTag('模糊匹配 ${hit.confidence}%', accent: true),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  matchNote ?? (hit.direct ? '题干与题库原文一致' : '按相似度匹配'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(size: 11, color: T.muted),
                ),
              ),
              Text('官方题库', style: T.mono(size: 10, weight: FontWeight.w500, color: T.muted2)),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepLine extends StatelessWidget {
  final String index;
  final String text;
  const _StepLine(this.index, this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: T.surfaceSink, shape: BoxShape.circle),
          child: Text(index, style: T.mono(size: 10, weight: FontWeight.w700, color: T.ink3)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: T.sans(size: 12, color: T.ink3, height: 1.5)),
        ),
      ],
    );
  }
}

class _UsageNote extends StatelessWidget {
  final bool autoOnly;
  final bool teacher;
  const _UsageNote({this.autoOnly = false, this.teacher = false});

  @override
  Widget build(BuildContext context) {
    final first = autoOnly
        ? (teacher
            ? '支持教师节「看图说话」与「谁是学霸」，识别后自动展示答案。'
            : '支持元宵节灯谜，识别后自动展示答案。')
        : '选择需要答题的窗口，答题时会自动截屏并搜索题目和答案。';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(color: T.surfaceSink, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline_rounded, size: 13, color: T.muted),
              const SizedBox(width: 5),
              Text('使用说明', style: T.sans(size: 11.5, weight: FontWeight.w700, color: T.ink3)),
            ],
          ),
          const SizedBox(height: 6),
          _NoteLine('1', first),
          const SizedBox(height: 4),
          const _NoteLine('2', '注意：若答题窗口位置偏移，请调整游戏分辨率使其恢复默认位置。', highlight: true),
          const SizedBox(height: 4),
          const _NoteLine('3', '仅截屏识别并展示答案，不会自动点击或操作游戏。'),
        ],
      ),
    );
  }
}

class _NoteLine extends StatelessWidget {
  final String index;
  final String text;
  final bool highlight;
  const _NoteLine(this.index, this.text, {this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 14,
          child: Text(
            index,
            style: T.mono(size: 10, weight: FontWeight.w700, color: highlight ? T.amber : T.muted2),
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: T.sans(
              size: 11.5,
              color: highlight ? T.amber : T.ink3,
              height: 1.5,
              weight: highlight ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
}

/* ------------------------------------------------------------------ */
/* 窗口选择弹窗                                                        */
/* ------------------------------------------------------------------ */

class _WindowPickerDialog extends StatefulWidget {
  final VoidCallback onClose;
  final ValueChanged<DesktopWindow> onStart;
  const _WindowPickerDialog({required this.onClose, required this.onStart});

  @override
  State<_WindowPickerDialog> createState() => _WindowPickerDialogState();
}

class _WindowPickerDialogState extends State<_WindowPickerDialog> {
  bool _checking = true;
  bool _access = false;
  bool _loading = false;
  List<DesktopWindow> _windows = const [];
  DesktopWindow? _selected;
  String? _error;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    if (!WindowOcr.supported) {
      setState(() {
        _checking = false;
        _access = false;
        _error = '自动搜索仅支持 macOS 与 Windows 桌面版';
      });
      return;
    }
    setState(() => _checking = true);
    final ok = await WindowOcr.requestAccess();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _access = ok;
    });
    if (ok) await _loadWindows();
  }

  Future<void> _loadWindows() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final windows = await WindowOcr.listWindows();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _windows = windows;
      final selected = _selected;
      if (selected != null && !windows.any((w) => w.id == selected.id)) {
        _selected = null;
      }
      if (windows.isEmpty) {
        _error = '没有找到可截图的窗口，请先打开游戏并进入答题界面。';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ModalCard(
      width: 580,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      onClose: widget.onClose,
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
            widget.onClose();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const ModalHead(
              icon: IconBadge(
                icon: Icons.center_focus_strong_rounded,
                tone: Tone.accent,
                size: 40,
                iconSize: 20,
                radius: 12,
              ),
              title: '选择答题窗口',
              sub: '选择需要答题的窗口，答题时会自动截屏并搜索题目和答案。',
            ),
            ..._buildBody(),
            ModalActions(
              children: [
                AppButton(
                  label: '取消',
                  variant: BtnVariant.secondary,
                  onPressed: widget.onClose,
                ),
                AppButton(
                  label: '开始监视',
                  variant: BtnVariant.accent,
                  onPressed: _selected == null || _checking ? null : () => widget.onStart(_selected!),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildBody() {
    if (_checking) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 34),
          child: Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: T.accent),
            ),
          ),
        ),
      ];
    }
    if (!_access) {
      final isWindows = defaultTargetPlatform == TargetPlatform.windows;
      return [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: T.amberSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x3397631A)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 15, color: T.amber),
                  const SizedBox(width: 6),
                  Text(
                    isWindows ? '无法开启窗口截屏' : '需要「屏幕录制」权限',
                    style: T.sans(size: 12.5, weight: FontWeight.w700, color: T.amber),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                isWindows
                    ? '请确认要答题的窗口没有被最小化，然后点击「重新检测」。'
                    : '请在 系统设置 → 隐私与安全性 → 屏幕录制 中允许 MhxyHelper，然后回到这里点击「重新检测」。'
                        '授权后若仍提示未授权，请退出并重新打开 MhxyHelper。',
                style: T.sans(size: 12.5, color: T.ink3, height: 1.6),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (!isWindows) ...[
                    AppButton(
                      label: '打开系统设置',
                      variant: BtnVariant.secondary,
                      height: 36,
                      leading: const Icon(Icons.settings_outlined, size: 14, color: T.ink2),
                      onPressed: WindowOcr.openSettings,
                    ),
                    const SizedBox(width: 8),
                  ],
                  AppButton(
                    label: '重新检测',
                    variant: BtnVariant.ink,
                    height: 36,
                    onPressed: _bootstrap,
                  ),
                ],
              ),
            ],
          ),
        ),
      ];
    }
    return [
      Row(
        children: [
          Text('屏幕上的窗口', style: T.sans(size: 12, weight: FontWeight.w600, color: T.ink2)),
          const SizedBox(width: 6),
          Text('${_windows.length}', style: T.mono(size: 11, weight: FontWeight.w600, color: T.muted2)),
          const Spacer(),
          IconBtn(
            icon: Icons.refresh_rounded,
            iconSize: 15,
            width: 28,
            height: 28,
            tooltip: '刷新窗口列表',
            onPressed: _loading ? null : _loadWindows,
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (_loading && _windows.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 30),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: T.accent),
            ),
          ),
        )
      else if (_error != null && !_loading)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 14),
          decoration: BoxDecoration(
            color: T.surfaceSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: T.line),
          ),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: T.sans(size: 12.5, color: T.muted, height: 1.6),
          ),
        )
      else if (_windows.isNotEmpty)
        Container(
          constraints: const BoxConstraints(maxHeight: 286),
          decoration: BoxDecoration(
            color: T.surfaceSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: T.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(6),
            child: Column(
              children: [
                for (var i = 0; i < _windows.length; i++) ...[
                  if (i > 0) const SizedBox(height: 4),
                  _WindowRow(
                    window: _windows[i],
                    selected: _selected?.id == _windows[i].id,
                    onTap: () => setState(() => _selected = _windows[i]),
                  ),
                ],
              ],
            ),
          ),
        ),
      if (_windows.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          '若列表中没有游戏窗口，请将游戏切换为窗口模式并保持可见（不要最小化）。',
          style: T.sans(size: 11.5, color: T.muted, height: 1.5),
        ),
      ],
    ];
  }
}

class _WindowRow extends StatelessWidget {
  final DesktopWindow window;
  final bool selected;
  final VoidCallback onTap;
  const _WindowRow({required this.window, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final meta = _windowMeta(window);
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? T.accentSoft : (hovered ? T.surface : Colors.transparent),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? T.accent : Colors.transparent),
        ),
        child: Row(
          children: [
            Icon(Icons.web_asset_rounded, size: 16, color: selected ? T.accentDeep : T.ink3),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    window.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.sans(
                      size: 13,
                      weight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: T.ink,
                    ),
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.sans(size: 11, color: T.muted),
                    ),
                  ],
                ],
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 8),
              const Icon(Icons.check_circle_rounded, size: 17, color: T.accent),
            ],
          ],
        ),
      ),
    );
  }
}
