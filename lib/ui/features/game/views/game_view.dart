import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import 'package:queens/domain/models/app_settings.dart';
import 'package:queens/domain/use_cases/cell_rules.dart';
import 'package:queens/ui/core/theme/app_colors.dart';
import 'package:queens/ui/core/widgets/tangible_button.dart';
import 'package:queens/ui/core/widgets/crown_widget.dart';
import 'package:queens/ui/core/widgets/cross_widget.dart';
import 'package:queens/ui/features/game/view_models/game_view_model.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:queens/ui/providers.dart';

class GameView extends ConsumerStatefulWidget {
  const GameView({
    super.key,
    required this.levelNumber,
    this.isRandom = false,
    this.randomDifficulty = 'Easy',
  });

  final int levelNumber;
  final bool isRandom;
  final String randomDifficulty;

  @override
  ConsumerState<GameView> createState() => _GameViewState();
}

class _GameViewState extends ConsumerState<GameView> {
  CellState? _dragTargetState;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      if (widget.isRandom) {
        ref.read(gameViewModelProvider.notifier).loadRandomLevel(widget.randomDifficulty);
      } else {
        ref.read(gameViewModelProvider.notifier).loadLevel(widget.levelNumber);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(gameViewModelProvider.select((s) => (
      s.isLoading,
      s.error,
      s.isComplete,
      s.level,
      s.board,
      s.conflicts,
      s.moveCount,
      s.canUndo,
      s.hintCell,
      s.hintsRemaining,
      s.isRandomMode,
      s.randomDifficulty,
      s.randomGridSize,
    )));
    final state = ref.read(gameViewModelProvider);

    ref.listen<GameViewModelState>(gameViewModelProvider, (prev, next) {
      if (next.isComplete && !(prev?.isComplete ?? false)) {
        _onLevelComplete(next);
      }
    });

    return PopScope(
      canPop: state.isComplete || state.isLoading || state.error != null,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _confirmLeave(context);
        if (leave && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
                // Top Navigation Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _circleButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        iconSize: 18,
                        onTap: () => Navigator.maybePop(context),
                      ),
                      Text(
                        state.isRandomMode
                            ? '${state.level?.gridSize ?? state.randomGridSize ?? 5}x${state.level?.gridSize ?? state.randomGridSize ?? 5}'
                            : 'LEVEL ${widget.levelNumber}',
                        style: TextStyle(
                          fontFamily: 'BebasNeue',
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: AppColors.headingDark,
                          letterSpacing: 1.0,
                        ),
                      ),
                      _circleButton(
                        icon: Icons.refresh_rounded,
                        iconSize: 20,
                        onTap: () => ref
                            .read(gameViewModelProvider.notifier)
                            .resetLevel(),
                      ),
                    ],
                  ),
                ),

                // Game body
                Expanded(
                  child: state.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : state.error != null
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(state.error!, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 16),
                                  ElevatedButton(
                                    onPressed: () => ref
                                        .read(gameViewModelProvider.notifier)
                                        .resetLevel(),
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                            )
                          : _buildGame(state),
              ),
          ],
        ),
      ),
    ),
    );
  }

  Future<bool> _confirmLeave(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.75),
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppColors.border,
              width: 1.5,
            ),
          ),
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'LEAVE GAME?',
                style: TextStyle(
                  fontFamily: 'BebasNeue',
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: AppColors.headingDark,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: TangibleButton(
                      text: 'CANCEL',
                      isSecondary: true,
                      height: 46,
                      onPressed: () => Navigator.pop(dialogContext, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TangibleButton(
                      text: 'LEAVE',
                      backgroundColor: const Color(0xFFD32F2F),
                      textColor: Colors.white,
                      borderColor: const Color(0xFFFF5252),
                      height: 46,
                      onPressed: () => Navigator.pop(dialogContext, true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return result ?? false;
  }

  Widget _buildGame(GameViewModelState state) {
    final level = state.level;
    if (level == null) return const SizedBox.shrink();

    // Count currently placed queens
    int queenCount = 0;
    for (int r = 0; r < level.gridSize; r++) {
      for (int c = 0; c < level.gridSize; c++) {
        if (state.board[r][c] == CellState.queen) {
          queenCount++;
        }
      }
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _stat('MOVES', '${state.moveCount}', Icons.trending_up_rounded),
              _verticalDivider(),
              Consumer(
                builder: (context, ref, _) {
                  final elapsedSeconds = ref.watch(
                    gameViewModelProvider.select((s) => s.elapsedSeconds),
                  );
                  return _stat('TIME', _formatTime(elapsedSeconds), Icons.timer_outlined);
                },
              ),
              _verticalDivider(),
              _stat('QUEENS', '$queenCount/${level.gridSize}', Icons.star_rounded),
            ],
          ),
        ),

        // Grid Container
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: RepaintBoundary(
                child: AspectRatio(
                  aspectRatio: 1.0,
                  child: Container(
                    color: Colors.transparent,
                      child: LayoutBuilder(
                      builder: (context, constraints) {
                        final N = level.gridSize;
                        final cellSize = constraints.maxWidth / N;
                        final settings = ref.watch(settingsProvider);
                        final blockedGrid = !settings.isAutoCrossDisabled
                            ? CellRules.computeBlockedGrid(state.board, level)
                            : null;
                        final isColorblindMode = settings.isColorblindMode;

                      return GestureDetector(
                        onPanStart: (details) {
                          _handlePan(details.localPosition, constraints, N, isStart: true);
                        },
                        onPanUpdate: (details) {
                          _handlePan(details.localPosition, constraints, N, isStart: false);
                        },
                        onPanEnd: (details) {
                          _dragTargetState = null;
                        },
                        child: Column(
                          children: List.generate(N, (r) {
                          return Expanded(
                            child: Row(
                              children: List.generate(N, (c) {
                                final cellState = state.board[r][c];
                                final hasConflict = state.conflicts[r][c];
                                final regionIndex = level.colorRegions[r][c];
                                final regionColor = level.regionColors[regionIndex];
                                final blocked = blockedGrid != null && blockedGrid[r][c];
                                final isHinted =
                                    state.hintCell == r * N + c;

                                Border? regionBorder;
                                if (isColorblindMode) {
                                  final topDiff = r == 0 || level.colorRegions[r - 1][c] != regionIndex;
                                  final bottomDiff = r == N - 1 || level.colorRegions[r + 1][c] != regionIndex;
                                  final leftDiff = c == 0 || level.colorRegions[r][c - 1] != regionIndex;
                                  final rightDiff = c == N - 1 || level.colorRegions[r][c + 1] != regionIndex;

                                  const borderSide = BorderSide(
                                    color: Colors.black,
                                    width: 3.0,
                                  );

                                  regionBorder = Border(
                                    top: topDiff ? borderSide : BorderSide.none,
                                    bottom: bottomDiff ? borderSide : BorderSide.none,
                                    left: leftDiff ? borderSide : BorderSide.none,
                                    right: rightDiff ? borderSide : BorderSide.none,
                                  );
                                }

                                return Expanded(
                                  child: QueensCell(
                                    cellSize: cellSize,
                                    cellState: cellState,
                                    hasConflict: hasConflict,
                                    isAutoBlocked: blocked,
                                    isHinted: isHinted,
                                    regionColor: regionColor,
                                    regionBorder: regionBorder,
                                    crownSkin: settings.crownSkin,
                                    onTap: () {
                                      ref.read(gameViewModelProvider.notifier).toggleCell(r, c);
                                    },
                                  ),
                                );
                              }),
                            ),
                          );
                        }),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
        ),
        if (state.isComplete)
          _buildCompletedBottom(state)
        else ...[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: (state.canUndo && !state.isComplete)
                    ? () {
                        HapticFeedback.lightImpact();
                        ref.read(gameViewModelProvider.notifier).undo();
                      }
                    : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(
                      alpha: (state.canUndo && !state.isComplete) ? 1.0 : 0.35,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: (state.canUndo && !state.isComplete)
                          ? AppColors.border
                          : AppColors.border.withValues(alpha: 0.4),
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.undo_rounded,
                        color: AppColors.headingDark.withValues(
                          alpha: (state.canUndo && !state.isComplete) ? 1.0 : 0.35,
                        ),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'UNDO',
                        style: TextStyle(
                          fontFamily: 'BebasNeue',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.headingDark.withValues(
                            alpha: (state.canUndo && !state.isComplete) ? 1.0 : 0.35,
                          ),
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (ref.watch(settingsProvider).isHintEnabled) ...[
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: (state.hintsRemaining > 0 && !state.isComplete)
                      ? () => ref.read(gameViewModelProvider.notifier).revealHint()
                      : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.surface.withValues(
                        alpha: (state.hintsRemaining > 0 && !state.isComplete) ? 1.0 : 0.35,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: state.hintsRemaining > 0
                            ? AppColors.border
                            : AppColors.border.withValues(alpha: 0.4),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.lightbulb_rounded,
                          color: const Color(0xFFFFCC00).withValues(
                            alpha: (state.hintsRemaining > 0 && !state.isComplete) ? 1.0 : 0.35,
                          ),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'HINT (${state.hintsRemaining}/2)',
                          style: TextStyle(
                            fontFamily: 'BebasNeue',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.headingDark.withValues(
                              alpha: (state.hintsRemaining > 0 && !state.isComplete) ? 1.0 : 0.35,
                            ),
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'TAP: CYCLE [ EMPTY ➔ X ➔ QUEEN ♕ ]',
              style: TextStyle(
                fontFamily: 'BebasNeue',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppColors.subtext,
                letterSpacing: 1.0,
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _handlePan(Offset localPosition, BoxConstraints constraints, int N, {bool isStart = false}) {
    final cellWidth = constraints.maxWidth / N;
    final cellHeight = constraints.maxHeight / N;

    final c = (localPosition.dx / cellWidth).floor();
    final r = (localPosition.dy / cellHeight).floor();

    if (r >= 0 && r < N && c >= 0 && c < N) {
      final stateProvider = ref.read(gameViewModelProvider);
      final current = stateProvider.board[r][c];

      if (isStart) {
        if (current == CellState.empty) {
          _dragTargetState = CellState.x;
        } else if (current == CellState.x) {
          _dragTargetState = CellState.empty;
        } else {
          _dragTargetState = null;
        }
      }

      if (_dragTargetState != null && current != _dragTargetState) {
        if (current == CellState.queen) return;
        final settings = ref.read(settingsProvider);
        final level = stateProvider.level;
        final isBlocked = level != null &&
            !settings.isAutoCrossDisabled &&
            CellRules.isCellBlocked(r, c, stateProvider.board, level);
        if (isBlocked) return;
        ref.read(gameViewModelProvider.notifier).setCellState(r, c, _dragTargetState!);
      }
    }
  }

  Widget _circleButton({
    required IconData icon,
    required VoidCallback onTap,
    double iconSize = 20,
    bool enabled = true,
  }) {
    return GestureDetector(
      onTap: enabled ? () {
        HapticFeedback.lightImpact();
        onTap();
      } : null,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: enabled ? 1.0 : 0.35),
          shape: BoxShape.circle,
          border: Border.all(
            color: AppColors.border.withValues(alpha: enabled ? 1.0 : 0.35),
            width: 1.0,
          ),
        ),
        child: Icon(
          icon,
          size: iconSize,
          color: AppColors.headingDark.withValues(alpha: enabled ? 1.0 : 0.35),
        ),
      ),
    );
  }

  String _formatTime(int totalSeconds) {
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _stat(String label, String value, IconData icon) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 18,
          color: AppColors.headingDark,
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'BebasNeue',
            fontSize: 24,
            fontWeight: FontWeight.w900,
            color: AppColors.headingDark,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'BebasNeue',
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: AppColors.subtext,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }

  Widget _verticalDivider() {
    return Container(
      width: 1,
      height: 32,
      color: AppColors.gridLines,
    );
  }

  Future<void> _onLevelComplete(GameViewModelState state) async {
    await ref.read(gameViewModelProvider.notifier).completeLevel();
  }

  Widget _buildCompletedBottom(GameViewModelState state) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'LEVEL COMPLETE!',
            style: TextStyle(
              fontFamily: 'BebasNeue',
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: AppColors.headingDark,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 10),
          TangibleButton(
            text: state.isRandomMode ? 'Play Again' : 'Next Level',
            height: 38,
            fontSize: 15,
            fontWeight: FontWeight.normal,
            backgroundColor: AppColors.primary,
            textColor: AppColors.headingDark,
            borderColor: AppColors.border,
            onPressed: () {
              final notifier = ref.read(gameViewModelProvider.notifier);
              if (state.isRandomMode) {
                notifier.loadRandomLevel(state.randomDifficulty ?? 'Easy');
              } else {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (context) => GameView(levelNumber: widget.levelNumber + 1),
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 8),
          TangibleButton(
            text: 'Buy Me a Coffee',
            isSecondary: true,
            height: 38,
            fontSize: 15,
            fontWeight: FontWeight.normal,
            backgroundColor: AppColors.surface,
            textColor: AppColors.headingDark,
            borderColor: AppColors.border,
            onPressed: _openKoFiUrl,
          ),
        ],
      ),
    );
  }

  Future<void> _openKoFiUrl() async {
    final Uri uri = Uri.parse('https://ko-fi.com/sidhant947');
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      try {
        await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      } catch (_) {}
    }
  }
}

class QueensCell extends StatefulWidget {
  const QueensCell({
    super.key,
    required this.cellSize,
    required this.cellState,
    required this.hasConflict,
    required this.isAutoBlocked,
    required this.isHinted,
    required this.regionColor,
    required this.crownSkin,
    this.regionBorder,
    required this.onTap,
  });

  final double cellSize;
  final CellState cellState;
  final bool hasConflict;
  final bool isAutoBlocked;
  final bool isHinted;
  final Color regionColor;
  final CrownSkin crownSkin;
  final Border? regionBorder;
  final VoidCallback onTap;

  @override
  State<QueensCell> createState() => _QueensCellState();
}

class _QueensCellState extends State<QueensCell> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _scaleAnimation = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
    if (widget.cellState != CellState.empty) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant QueensCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cellState != widget.cellState) {
      if (widget.cellState != CellState.empty) {
        _controller.forward(from: 0.0);
      } else {
        _controller.reverse(from: 1.0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        margin: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(
          color: widget.regionColor,
          border: widget.regionBorder,
        ),
        alignment: Alignment.center,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (widget.isHinted)
              Positioned.fill(
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: GameColors.border, width: 1.0),
                  ),
                ),
              ),
            _buildContent(widget.crownSkin, widget.cellSize),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(CrownSkin crownSkin, double cellSize) {
    final Color activeIconColor = GameColors.headingDark;
    final pieceSize = crownSkin.assetPath != null
        ? (cellSize * 0.82).clamp(16.0, 72.0)
        : (cellSize * 0.68).clamp(16.0, 56.0);

    if (widget.cellState == CellState.queen) {
      return ScaleTransition(
        scale: _scaleAnimation,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (widget.hasConflict)
              Container(
                width: cellSize * 0.88,
                height: cellSize * 0.88,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.4),
                  shape: BoxShape.circle,
                ),
              ),
            CrownWidget(
              color: widget.hasConflict ? Colors.black : activeIconColor,
              size: pieceSize,
              skin: crownSkin,
            ),
          ],
        ),
      );
    } else if (widget.cellState == CellState.x) {
      final xSize = (cellSize * 0.72).clamp(18.0, 56.0);
      return ScaleTransition(
        scale: _scaleAnimation,
        child: CrossWidget(
          size: xSize,
          color: Colors.white,
        ),
      );
    } else if (widget.isAutoBlocked) {
      final crossSize = (cellSize * 0.54).clamp(14.0, 42.0);
      return CrossWidget(
        size: crossSize,
        color: Colors.white.withValues(alpha: 0.75),
      );
    }
    return const SizedBox.shrink();
  }
}
