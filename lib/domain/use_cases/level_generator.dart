import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:queens/domain/models/game_level.dart';
import 'package:queens/ui/core/theme/app_colors.dart';

class LevelGenerator {
  final Map<int, GameLevel> _cache = {};
  final Map<int, Future<GameLevel>> _inFlight = {};

  GameLevel generate(int levelNumber) {
    GameLevel level;
    if (_cache.containsKey(levelNumber)) {
      level = _cache.remove(levelNumber)!;
    } else {
      level = _generateInternal(levelNumber);
    }
    _pregenerateNext(levelNumber + 1);
    return level;
  }

  Future<GameLevel> generateAsync(int levelNumber) async {
    GameLevel level;
    if (_cache.containsKey(levelNumber)) {
      level = _cache.remove(levelNumber)!;
    } else if (_inFlight.containsKey(levelNumber)) {
      level = await _inFlight[levelNumber]!;
      _cache.remove(levelNumber);
    } else {
      final future = compute(_isolateGenerate, levelNumber);
      _inFlight[levelNumber] = future;
      try {
        level = await future;
      } finally {
        _inFlight.remove(levelNumber);
      }
      _cache.remove(levelNumber);
    }
    _pregenerateNext(levelNumber + 1);
    return level;
  }

  GameLevel _generateInternal(int levelNumber) {
    final random = Random(levelNumber);
    final gridSize = _getGridSize(levelNumber);
    final snakeFactor = _getSnakeFactor(levelNumber);
    final varianceFactor = _getVarianceFactor(levelNumber);
    return _generateLevelWithSeed(
      levelNumber,
      gridSize,
      random,
      snakeFactor: snakeFactor,
      varianceFactor: varianceFactor,
    );
  }

  void pregenerateAround(int currentLevel, {int range = 1}) {
    for (int i = 0; i <= range; i++) {
      final levelNumber = currentLevel + i;
      if (levelNumber < 1) continue;
      if (!_cache.containsKey(levelNumber) && !_inFlight.containsKey(levelNumber)) {
        final future = compute(_isolateGenerate, levelNumber);
        _inFlight[levelNumber] = future;
        future.then((level) {
          _cache[levelNumber] = level;
          _inFlight.remove(levelNumber);
        }).catchError((e) {
          _inFlight.remove(levelNumber);
        });
      }
    }
  }

  void _pregenerateNext(int startLevel) {
    pregenerateAround(startLevel, range: 1);
  }

  static GameLevel _isolateGenerate(int levelNumber) {
    return LevelGenerator()._generateInternal(levelNumber);
  }

  static GameLevel _isolateGenerateRandom(Map<String, int> params) {
    return LevelGenerator().generateRandom(
      gridSize: params['gridSize']!,
      seed: params['seed']!,
    );
  }

  Future<GameLevel> generateRandomAsync({required int gridSize, required int seed}) {
    return compute(_isolateGenerateRandom, {'gridSize': gridSize, 'seed': seed});
  }

  GameLevel generateRandom({required int gridSize, required int seed}) {
    final random = Random(seed);
    final snakeFactor = (gridSize >= 10) ? 0.75 : (gridSize >= 8 ? 0.55 : 0.35);
    final varianceFactor = (gridSize >= 10) ? 0.60 : (gridSize >= 8 ? 0.40 : 0.20);
    return _generateLevelWithSeed(
      -1,
      gridSize,
      random,
      snakeFactor: snakeFactor,
      varianceFactor: varianceFactor,
    );
  }

  int _getGridSize(int level) {
    if (level <= 5) return 5;
    if (level <= 20) return 6;
    if (level <= 45) return 7;
    if (level <= 80) return 8;
    if (level <= 130) return 9;
    if (level <= 190) return 10;
    if (level <= 250) return 11;
    return 12;
  }

  double _getSnakeFactor(int level) {
    if (level <= 5) return 0.10;
    if (level <= 20) return 0.25;
    if (level <= 45) return 0.40;
    if (level <= 80) return 0.55;
    if (level <= 130) return 0.68;
    if (level <= 190) return 0.78;
    if (level <= 250) return 0.85;
    return 0.90;
  }

  double _getVarianceFactor(int level) {
    if (level <= 5) return 0.05;
    if (level <= 20) return 0.15;
    if (level <= 45) return 0.28;
    if (level <= 80) return 0.40;
    if (level <= 130) return 0.52;
    if (level <= 190) return 0.64;
    if (level <= 250) return 0.74;
    return 0.80;
  }

  GameLevel _generateLevelWithSeed(
    int levelNumber,
    int gridSize,
    Random random, {
    double snakeFactor = 0.3,
    double varianceFactor = 0.2,
  }) {
    var queenCols = List<int>.filled(gridSize, -1);
    var colorRegions = List.generate(gridSize, (_) => List<int>.filled(gridSize, -1));
    var finalColors = <Color>[];
    final visitStamps = List<int>.filled(gridSize * gridSize, 0);
    final bfsQueue = List<int>.filled(gridSize * gridSize, 0);
    int visitId = 0;

    int attempt = 0;
    while (true) {
      attempt++;
      final subSeed = levelNumber >= 0
          ? (levelNumber * 1000 + attempt)
          : random.nextInt(1000000);
      final subRandom = Random(subSeed);

      queenCols = List<int>.filled(gridSize, -1);
      final solved = _solveQueens(0, gridSize, queenCols, subRandom);
      if (!solved) continue;

      colorRegions = List.generate(gridSize, (_) => List<int>.filled(gridSize, -1));
      for (int r = 0; r < gridSize; r++) {
        colorRegions[r][queenCols[r]] = r;
      }

      final regionWeights = List<double>.generate(gridSize, (i) {
        final variance = (subRandom.nextDouble() * 2.0 - 1.0) * varianceFactor;
        return (1.0 + variance).clamp(0.4, 2.0);
      });

      final activeFrontier = <Point<int>>[];
      final lastDirections = <int, Point<int>>{};

      for (int r = 0; r < gridSize; r++) {
        activeFrontier.add(Point(r, queenCols[r]));
      }

      int unassignedCells = (gridSize * gridSize) - gridSize;

      while (unassignedCells > 0 && activeFrontier.isNotEmpty) {
        final pickIdx = subRandom.nextInt(activeFrontier.length);
        final currentPoint = activeFrontier[pickIdx];
        activeFrontier[pickIdx] = activeFrontier.last;
        activeFrontier.removeLast();
        final r = currentPoint.x;
        final c = currentPoint.y;
        final currentRegion = colorRegions[r][c];

        final candidates = [
          Point(r - 1, c),
          Point(r + 1, c),
          Point(r, c - 1),
          Point(r, c + 1),
        ].where((p) =>
            p.x >= 0 &&
            p.x < gridSize &&
            p.y >= 0 &&
            p.y < gridSize &&
            colorRegions[p.x][p.y] == -1).toList();

        if (candidates.isEmpty) continue;

        Point<int> chosen;
        final lastDir = lastDirections[currentRegion];
        if (lastDir != null &&
            subRandom.nextDouble() < snakeFactor &&
            candidates.any((p) => (p.x - r == lastDir.x && p.y - c == lastDir.y))) {
          chosen = candidates.firstWhere((p) => (p.x - r == lastDir.x && p.y - c == lastDir.y));
        } else {
          chosen = candidates[subRandom.nextInt(candidates.length)];
        }

        colorRegions[chosen.x][chosen.y] = currentRegion;
        lastDirections[currentRegion] = Point(chosen.x - r, chosen.y - c);
        unassignedCells--;

        final expansionChance = regionWeights[currentRegion];
        if (subRandom.nextDouble() <= expansionChance) {
          activeFrontier.add(chosen);
        } else {
          activeFrontier.insert(0, chosen);
        }

        if (candidates.length > 1 && subRandom.nextDouble() < (1.0 - snakeFactor)) {
          activeFrontier.add(currentPoint);
        }
      }

      while (unassignedCells > 0) {
        bool progress = false;
        for (int r = 0; r < gridSize; r++) {
          for (int c = 0; c < gridSize; c++) {
            if (colorRegions[r][c] == -1) {
              final adj = [
                Point(r - 1, c),
                Point(r + 1, c),
                Point(r, c - 1),
                Point(r, c + 1),
              ].where((p) =>
                  p.x >= 0 &&
                  p.x < gridSize &&
                  p.y >= 0 &&
                  p.y < gridSize &&
                  colorRegions[p.x][p.y] != -1).toList();
              if (adj.isNotEmpty) {
                final picked = adj[subRandom.nextInt(adj.length)];
                colorRegions[r][c] = colorRegions[picked.x][picked.y];
                unassignedCells--;
                progress = true;
              }
            }
          }
        }
        if (!progress) break;
      }

      bool success = false;
      int mutations = 0;
      final maxMutations = (60 + (snakeFactor * 40)).round();

      while (mutations < maxMutations) {
        final altSolution = _findAlternativeSolution(gridSize, colorRegions, queenCols);
        if (altSolution == null) {
          success = true;
          break;
        }
        if (altSolution.isEmpty) {
          success = false;
          break;
        }

        final diffCells = <Point<int>>[];
        for (int r = 0; r < gridSize; r++) {
          if (altSolution[r] != queenCols[r]) {
            diffCells.add(Point(r, altSolution[r]));
          }
        }

        diffCells.shuffle(subRandom);
        bool mutated = false;

        for (final cell in diffCells) {
          final r = cell.x;
          final c = cell.y;
          final currentRegion = colorRegions[r][c];

          if (queenCols[currentRegion] == c && currentRegion == r) {
            continue;
          }

          if (!_isRegionConnectedWithoutCell(
            gridSize,
            colorRegions,
            currentRegion,
            r,
            c,
            queenCols,
            visitStamps,
            bfsQueue,
            ++visitId,
          )) {
            continue;
          }

          final neighbors = [
            Point(r - 1, c),
            Point(r + 1, c),
            Point(r, c - 1),
            Point(r, c + 1),
          ];
          neighbors.shuffle(subRandom);

          for (final n in neighbors) {
            if (n.x >= 0 && n.x < gridSize && n.y >= 0 && n.y < gridSize) {
              final neighborRegion = colorRegions[n.x][n.y];
              if (neighborRegion != currentRegion) {
                colorRegions[r][c] = neighborRegion;
                mutations++;
                mutated = true;
                break;
              }
            }
          }
          if (mutated) break;
        }

        if (!mutated) {
          break;
        }
      }

      if (success) {
        finalColors = _pickColors(gridSize, subRandom, gridSize, colorRegions);
        break;
      }
    }

    return GameLevel(
      levelNumber: levelNumber,
      gridSize: gridSize,
      colorRegions: colorRegions,
      regionColors: finalColors,
      solutionCols: List<int>.unmodifiable(queenCols),
    );
  }

  bool _isRegionConnectedWithoutCell(
    int gridSize,
    List<List<int>> colorRegions,
    int region,
    int removeR,
    int removeC,
    List<int> queenCols,
    List<int> visitStamps,
    List<int> bfsQueue,
    int visitId,
  ) {
    final seedR = region;
    final seedC = queenCols[region];
    if (seedR == removeR && seedC == removeC) return false;

    final seedIdx = seedR * gridSize + seedC;
    final removeIdx = removeR * gridSize + removeC;
    visitStamps[seedIdx] = visitId;
    bfsQueue[0] = seedIdx;
    int head = 0;
    int tail = 1;

    while (head < tail) {
      final curr = bfsQueue[head++];
      final r = curr ~/ gridSize;
      final c = curr % gridSize;

      if (r > 0) {
        final nIdx = curr - gridSize;
        if (nIdx != removeIdx && visitStamps[nIdx] != visitId && colorRegions[r - 1][c] == region) {
          visitStamps[nIdx] = visitId;
          bfsQueue[tail++] = nIdx;
        }
      }
      if (r + 1 < gridSize) {
        final nIdx = curr + gridSize;
        if (nIdx != removeIdx && visitStamps[nIdx] != visitId && colorRegions[r + 1][c] == region) {
          visitStamps[nIdx] = visitId;
          bfsQueue[tail++] = nIdx;
        }
      }
      if (c > 0) {
        final nIdx = curr - 1;
        if (nIdx != removeIdx && visitStamps[nIdx] != visitId && colorRegions[r][c - 1] == region) {
          visitStamps[nIdx] = visitId;
          bfsQueue[tail++] = nIdx;
        }
      }
      if (c + 1 < gridSize) {
        final nIdx = curr + 1;
        if (nIdx != removeIdx && visitStamps[nIdx] != visitId && colorRegions[r][c + 1] == region) {
          visitStamps[nIdx] = visitId;
          bfsQueue[tail++] = nIdx;
        }
      }
    }

    int total = 0;
    for (int r = 0; r < gridSize; r++) {
      final row = colorRegions[r];
      for (int c = 0; c < gridSize; c++) {
        if (row[c] == region && !(r == removeR && c == removeC)) {
          total++;
        }
      }
    }

    return tail == total;
  }

  List<int>? _findAlternativeSolution(
    int gridSize,
    List<List<int>> colorRegions,
    List<int> targetSolution,
  ) {
    final allMask = (1 << gridSize) - 1;
    final queenCols = List<int>.filled(gridSize, -1);
    int colsUsedMask = 0;
    int regionsUsedMask = 0;
    int rowsUsedMask = 0;
    List<int>? alternative;
    int visits = 0;

    void solve(int placedCount, bool hasDiverged) {
      visits++;
      if (visits > 10000) {
        alternative = const <int>[];
        return;
      }
      if (alternative != null) return;

      if (placedCount == gridSize) {
        if (hasDiverged) {
          alternative = List<int>.from(queenCols);
        }
        return;
      }

      int bestRow = -1;
      int bestMask = 0;
      int bestCount = gridSize + 1;
      int allValidCols = 0;
      int allValidRegions = 0;

      for (int r = 0; r < gridSize; r++) {
        if ((rowsUsedMask & (1 << r)) != 0) continue;

        int blocked = colsUsedMask;
        if (r > 0 && queenCols[r - 1] != -1) {
          blocked |= (7 << queenCols[r - 1]) >> 1;
        }
        if (r + 1 < gridSize && queenCols[r + 1] != -1) {
          blocked |= (7 << queenCols[r + 1]) >> 1;
        }

        int candidates = allMask & ~blocked;
        if (candidates == 0) return;

        final rowRegions = colorRegions[r];
        int validMask = 0;
        int validCount = 0;
        int rem = candidates;
        while (rem != 0) {
          final bit = rem & -rem;
          final c = bit.bitLength - 1;
          final region = rowRegions[c];
          if (region >= 0 && region < gridSize && (regionsUsedMask & (1 << region)) == 0) {
            validMask |= bit;
            validCount++;
            allValidRegions |= (1 << region);
          }
          rem ^= bit;
        }

        if (validCount == 0) return;
        allValidCols |= validMask;
        if (validCount < bestCount) {
          bestCount = validCount;
          bestRow = r;
          bestMask = validMask;
          if (bestCount == 1) break;
        }
      }

      if (bestCount > 1) {
        if ((allValidCols | colsUsedMask) != allMask) return;
        if ((allValidRegions | regionsUsedMask) != allMask) return;
      }

      final rowBit = 1 << bestRow;
      final rowRegions = colorRegions[bestRow];
      final targetCol = targetSolution[bestRow];

      rowsUsedMask |= rowBit;
      int rem = bestMask;
      while (rem != 0) {
        final colBit = rem & -rem;
        final c = colBit.bitLength - 1;
        final regionBit = 1 << rowRegions[c];

        colsUsedMask |= colBit;
        regionsUsedMask |= regionBit;
        queenCols[bestRow] = c;

        solve(placedCount + 1, hasDiverged || (c != targetCol));

        colsUsedMask &= ~colBit;
        regionsUsedMask &= ~regionBit;
        queenCols[bestRow] = -1;

        if (alternative != null) break;
        rem ^= colBit;
      }
      rowsUsedMask &= ~rowBit;
    }

    solve(0, false);
    return alternative;
  }

  bool _solveQueens(int row, int gridSize, List<int> queenCols, Random random) {
    if (row == gridSize) return true;

    final cols = List<int>.generate(gridSize, (i) => i)..shuffle(random);

    for (final c in cols) {
      bool ok = true;
      for (int r = 0; r < row; r++) {
        final qc = queenCols[r];
        if (qc == c || (qc - c).abs() <= 1 && (r - row).abs() <= 1) {
          ok = false;
          break;
        }
      }
      if (!ok) continue;

      queenCols[row] = c;
      if (_solveQueens(row + 1, gridSize, queenCols, random)) {
        return true;
      }
      queenCols[row] = -1;
    }
    return false;
  }

  List<Color> _pickColors(int count, Random random, int gridSize, List<List<int>> colorRegions) {
    final available = List<Color>.from(AppColors.queensColors);
    final chosenColors = <Color>[];

    for (int i = 0; i < count; i++) {
      chosenColors.add(available[i % available.length]);
    }

    final adj = List.generate(count, (_) => <int>{});
    for (int r = 0; r < gridSize; r++) {
      for (int c = 0; c < gridSize; c++) {
        final reg = colorRegions[r][c];
        if (r + 1 < gridSize) {
          final regBelow = colorRegions[r + 1][c];
          if (reg != regBelow) {
            adj[reg].add(regBelow);
            adj[regBelow].add(reg);
          }
        }
        if (c + 1 < gridSize) {
          final regRight = colorRegions[r][c + 1];
          if (reg != regRight) {
            adj[reg].add(regRight);
            adj[regRight].add(reg);
          }
        }
      }
    }

    double colorDistance(Color a, Color b) {
      final r1 = (a.r * 255.0);
      final g1 = (a.g * 255.0);
      final b1 = (a.b * 255.0);
      final r2 = (b.r * 255.0);
      final g2 = (b.g * 255.0);
      final b2 = (b.b * 255.0);
      return sqrt((r1 - r2) * (r1 - r2) + (g1 - g2) * (g1 - g2) + (b1 - b2) * (b1 - b2));
    }

    double calculateScore(List<Color> assignment) {
      double minScore = double.infinity;
      for (int i = 0; i < count; i++) {
        for (final j in adj[i]) {
          final dist = colorDistance(assignment[i], assignment[j]);
          if (dist < minScore) {
            minScore = dist;
          }
        }
      }
      return minScore;
    }

    List<Color> bestAssignment = List.from(chosenColors);
    double bestScore = calculateScore(bestAssignment);

    bool improved = true;
    while (improved) {
      improved = false;
      for (int i = 0; i < count; i++) {
        for (int j = i + 1; j < count; j++) {
          final testAssignment = List<Color>.from(bestAssignment);
          final temp = testAssignment[i];
          testAssignment[i] = testAssignment[j];
          testAssignment[j] = temp;
          
          final score = calculateScore(testAssignment);
          if (score > bestScore) {
            bestScore = score;
            bestAssignment = testAssignment;
            improved = true;
          }
        }
      }
    }

    return bestAssignment;
  }
}
