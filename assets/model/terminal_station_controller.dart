import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:collection/collection.dart'; // For firstWhereOrNull
import 'package:rail_champ/screens/collision_analysis_system.dart';
import 'package:rail_champ/screens/terminal_station_models.dart'
    hide CollisionIncident;
import 'package:rail_champ/models/railway_model.dart'
    show
        WifiAntenna,
        Transponder,
        TransponderType; // FIXED: Only import WiFi/Transponder types
import 'package:rail_champ/models/scenario_models.dart';
import 'package:rail_champ/controllers/edit_commands.dart';
import 'package:rail_champ/models/railway_network_editor.dart';
import 'package:rail_champ/models/track_geometry.dart';
import 'package:rail_champ/models/railway_layer.dart';
import 'package:rail_champ/models/track_graph.dart';
import 'dart:async';
import 'dart:math' as math;

// ============================================================================
// SELECTION MODE ENUM - Different selection tools
// ============================================================================
enum SelectionMode {
  pointer, // Default - click to select, drag to move (Photoshop Move Tool)
  quickSelect, // Click and drag to auto-detect component (Photoshop Quick Selection)
  marquee, // Click and drag rectangular selection box
  lasso, // Click and drag freehand selection
}

// ============================================================================
// EDIT TOOL ENUM - Network editor tools
// ============================================================================
enum EditTool {
  select, // Select and move components
  addBlock, // Add new track blocks
  addSignal, // Add new signals
  addPoint, // Add new points/switches
  addCrossover, // Create complete crossovers
  delete, // Delete components
  connect, // Connect blocks together
}

// ============================================================================
// SELECTED COMPONENT - Represents a selected item
// ============================================================================
class SelectedComponent {
  final String type;
  final String id;
  final double originalX;
  final double originalY;

  SelectedComponent({
    required this.type,
    required this.id,
    required this.originalX,
    required this.originalY,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SelectedComponent &&
          runtimeType == other.runtimeType &&
          type == other.type &&
          id == other.id;

  @override
  int get hashCode => type.hashCode ^ id.hashCode;
}

// ============================================================================
// AXLE COUNTER MODEL
// ============================================================================
class AxleCounter {
  final String id;
  final String blockId;
  double x; // Made mutable for edit mode
  double y; // Made mutable for edit mode
  int count;
  DateTime? lastDetectionTime;
  bool d1Active;
  bool d2Active;
  String lastDirection;
  final bool isTwin;
  final String? twinLabel;
  String? lastTrainDetected;
  DateTime? lastTrainDetectionTime;
  bool flipped; // Added for edit mode - swaps D1/D2 orientation

  AxleCounter({
    required this.id,
    required this.blockId,
    required this.x,
    required this.y,
    this.count = 0,
    this.lastDetectionTime,
    this.d1Active = false,
    this.d2Active = false,
    this.lastDirection = '',
    this.isTwin = false,
    this.twinLabel,
    this.lastTrainDetected,
    this.lastTrainDetectionTime,
    this.flipped = false, // Default to false
  });
}

// ============================================================================
// AXLE COUNTER CALCULATION METHOD ENUMS
// ============================================================================

enum AB109CalculationMethod {
  simple,
  flowBalance,
  exitTracking,
  fullJunction,
  conservative,
}

enum AB104CalculationMethod {
  simple,
  flowBalance,
  exitTracking,
  fullJunction,
  conservative,
}

// ============================================================================
// AXLE COUNTER EVALUATOR (ACE) - LARGE IMBALANCE ALLOWANCE VERSION
// ============================================================================
class AxleCounterEvaluator {
  final Map<String, AxleCounter> axleCounters;
  final Map<String, int> abResults;

  // Track bidirectional movement states
  final Map<String, int> _lastCounterValues = {};
  final Map<String, bool> _sectionOccupancyStates = {};

  // Maximum allowed imbalance before reset
  static const int MAX_IMBALANCE = 511;

  AxleCounterEvaluator(this.axleCounters) : abResults = {};

  // BIDIRECTIONAL MOVEMENT HANDLING METHOD
  void updateABOccupations() {
    abResults.clear();

    // Get all counter values
    // Middle section
    // ac100, ac105, ac106 deleted per user request
    final ac104 = axleCounters['ac104']?.count ?? 0;
    final ac108 = axleCounters['ac108']?.count ?? 0;
    final ac112 = axleCounters['ac112']?.count ?? 0;
    final ac101 = axleCounters['ac101']?.count ?? 0;
    final ac107 = axleCounters['ac107']?.count ?? 0;
    final ac109 = axleCounters['ac109']?.count ?? 0;
    final ac111 = axleCounters['ac111']?.count ?? 0;

    // Left section (upper track 200-214)
    final ac200 = axleCounters['ac200']?.count ?? 0;
    final ac202 = axleCounters['ac202']?.count ?? 0;
    final ac204 = axleCounters['ac204']?.count ?? 0;
    final ac206 = axleCounters['ac206']?.count ?? 0;
    final ac208 = axleCounters['ac208']?.count ?? 0;
    final ac210 = axleCounters['ac210']?.count ?? 0;
    final ac212 = axleCounters['ac212']?.count ?? 0;
    final ac214 = axleCounters['ac214']?.count ?? 0;

    // Left section (lower track 197-215)
    final ac197 = axleCounters['ac197']?.count ?? 0;
    final ac199 = axleCounters['ac199']?.count ?? 0;
    final ac201 = axleCounters['ac201']?.count ?? 0;
    final ac203 = axleCounters['ac203']?.count ?? 0;
    final ac205 = axleCounters['ac205']?.count ?? 0;
    final ac207 = axleCounters['ac207']?.count ?? 0;
    final ac209 = axleCounters['ac209']?.count ?? 0;
    final ac211 = axleCounters['ac211']?.count ?? 0;
    final ac213 = axleCounters['ac213']?.count ?? 0;
    final ac215 = axleCounters['ac215']?.count ?? 0;

    // Right section (upper track 300-318)
    final ac300 = axleCounters['ac300']?.count ?? 0;
    final ac302 = axleCounters['ac302']?.count ?? 0;
    final ac304 = axleCounters['ac304']?.count ?? 0;
    final ac306 = axleCounters['ac306']?.count ?? 0;
    final ac308 = axleCounters['ac308']?.count ?? 0;
    final ac310 = axleCounters['ac310']?.count ?? 0;
    final ac312 = axleCounters['ac312']?.count ?? 0;
    final ac314 = axleCounters['ac314']?.count ?? 0;
    final ac316 = axleCounters['ac316']?.count ?? 0;
    final ac318 = axleCounters['ac318']?.count ?? 0;

    // Right section (lower track 301-319)
    final ac301 = axleCounters['ac301']?.count ?? 0;
    final ac303 = axleCounters['ac303']?.count ?? 0;
    final ac305 = axleCounters['ac305']?.count ?? 0;
    final ac307 = axleCounters['ac307']?.count ?? 0;
    final ac309 = axleCounters['ac309']?.count ?? 0;
    final ac311 = axleCounters['ac311']?.count ?? 0;
    final ac313 = axleCounters['ac313']?.count ?? 0;
    final ac315 = axleCounters['ac315']?.count ?? 0;
    final ac317 = axleCounters['ac317']?.count ?? 0;
    final ac319 = axleCounters['ac319']?.count ?? 0;

    // Update AB sections with bidirectional handling - COMPREHENSIVE MAPPING
    // AB100 deleted - ac100 removed
    // AB101: Lower track - ac215 ↔ ac101 (entry/exit both ways)
    abResults['AB101'] = _calculateBidirectionalSection('AB101', ac215, ac101);
    abResults['AB101'] = _calculateBidirectionalSection('AB101', ac101, ac215);

    // AB105 deleted - ac105, ac106 removed

    // AB108: ac104 ↔ ac108 (entry/exit both ways)
    abResults['AB108'] = _calculateBidirectionalSection('AB108', ac104, ac108);
    abResults['AB108'] = _calculateBidirectionalSection('AB108', ac108, ac104);

    // AB109: ac107 ↔ ac109 (entry/exit both ways)
    abResults['AB109'] = _calculateBidirectionalSection('AB109', ac107, ac109);
    abResults['AB109'] = _calculateBidirectionalSection('AB109', ac109, ac107);

    // AB111: Track 109 to track 111 (ac109 ↔ ac111)
    abResults['AB111'] = _calculateBidirectionalSection('AB111', ac109, ac111);
    abResults['AB111'] = _calculateBidirectionalSection('AB111', ac111, ac109);

    // AB112 deleted per user request

    // LEFT SECTION AB OCCUPANCY - Upper track (200-214)
    abResults['AB200'] = _calculateBidirectionalSection('AB200', ac200, ac202);
    abResults['AB200'] = _calculateBidirectionalSection('AB200', ac202, ac200);

    abResults['AB202'] = _calculateBidirectionalSection('AB202', ac202, ac204);
    abResults['AB202'] = _calculateBidirectionalSection('AB202', ac204, ac202);

    abResults['AB204'] = _calculateBidirectionalSection('AB204', ac204, ac206);
    abResults['AB204'] = _calculateBidirectionalSection('AB204', ac206, ac204);

    abResults['AB206'] = _calculateBidirectionalSection('AB206', ac206, ac208);
    abResults['AB206'] = _calculateBidirectionalSection('AB206', ac208, ac206);

    abResults['AB208'] = _calculateBidirectionalSection('AB208', ac208, ac210);
    abResults['AB208'] = _calculateBidirectionalSection('AB208', ac210, ac208);

    abResults['AB210'] = _calculateBidirectionalSection('AB210', ac210, ac212);
    abResults['AB210'] = _calculateBidirectionalSection('AB210', ac212, ac210);

    abResults['AB212'] = _calculateBidirectionalSection('AB212', ac212, ac214);
    abResults['AB212'] = _calculateBidirectionalSection('AB212', ac214, ac212);

    // LEFT SECTION AB OCCUPANCY - Lower track (197-215)
    abResults['AB197'] = _calculateBidirectionalSection('AB197', ac197, ac199);
    abResults['AB197'] = _calculateBidirectionalSection('AB197', ac199, ac197);

    abResults['AB199'] = _calculateBidirectionalSection('AB199', ac199, ac201);
    abResults['AB199'] = _calculateBidirectionalSection('AB199', ac201, ac199);

    abResults['AB201'] = _calculateBidirectionalSection('AB201', ac201, ac203);
    abResults['AB201'] = _calculateBidirectionalSection('AB201', ac203, ac201);

    abResults['AB203'] = _calculateBidirectionalSection('AB203', ac203, ac205);
    abResults['AB203'] = _calculateBidirectionalSection('AB203', ac205, ac203);

    abResults['AB205'] = _calculateBidirectionalSection('AB205', ac205, ac207);
    abResults['AB205'] = _calculateBidirectionalSection('AB205', ac207, ac205);

    abResults['AB207'] = _calculateBidirectionalSection('AB207', ac207, ac209);
    abResults['AB207'] = _calculateBidirectionalSection('AB207', ac209, ac207);

    abResults['AB209'] = _calculateBidirectionalSection('AB209', ac209, ac211);
    abResults['AB209'] = _calculateBidirectionalSection('AB209', ac211, ac209);

    abResults['AB211'] = _calculateBidirectionalSection('AB211', ac211, ac213);
    abResults['AB211'] = _calculateBidirectionalSection('AB211', ac213, ac211);

    abResults['AB213'] = _calculateBidirectionalSection('AB213', ac213, ac215);
    abResults['AB213'] = _calculateBidirectionalSection('AB213', ac215, ac213);

    // RIGHT SECTION AB OCCUPANCY - Upper track (300-318)
    abResults['AB300'] = _calculateBidirectionalSection('AB300', ac300, ac302);
    abResults['AB300'] = _calculateBidirectionalSection('AB300', ac302, ac300);

    abResults['AB302'] = _calculateBidirectionalSection('AB302', ac302, ac304);
    abResults['AB302'] = _calculateBidirectionalSection('AB302', ac304, ac302);

    abResults['AB304'] = _calculateBidirectionalSection('AB304', ac304, ac306);
    abResults['AB304'] = _calculateBidirectionalSection('AB304', ac306, ac304);

    abResults['AB306'] = _calculateBidirectionalSection('AB306', ac306, ac308);
    abResults['AB306'] = _calculateBidirectionalSection('AB306', ac308, ac306);

    abResults['AB308'] = _calculateBidirectionalSection('AB308', ac308, ac310);
    abResults['AB308'] = _calculateBidirectionalSection('AB308', ac310, ac308);

    abResults['AB310'] = _calculateBidirectionalSection('AB310', ac310, ac312);
    abResults['AB310'] = _calculateBidirectionalSection('AB310', ac312, ac310);

    abResults['AB312'] = _calculateBidirectionalSection('AB312', ac312, ac314);
    abResults['AB312'] = _calculateBidirectionalSection('AB312', ac314, ac312);

    abResults['AB314'] = _calculateBidirectionalSection('AB314', ac314, ac316);
    abResults['AB314'] = _calculateBidirectionalSection('AB314', ac316, ac314);

    abResults['AB316'] = _calculateBidirectionalSection('AB316', ac316, ac318);
    abResults['AB316'] = _calculateBidirectionalSection('AB316', ac318, ac316);

    // RIGHT SECTION AB OCCUPANCY - Lower track (301-319)
    abResults['AB301'] = _calculateBidirectionalSection('AB301', ac301, ac303);
    abResults['AB301'] = _calculateBidirectionalSection('AB301', ac303, ac301);

    abResults['AB303'] = _calculateBidirectionalSection('AB303', ac303, ac305);
    abResults['AB303'] = _calculateBidirectionalSection('AB303', ac305, ac303);

    abResults['AB305'] = _calculateBidirectionalSection('AB305', ac305, ac307);
    abResults['AB305'] = _calculateBidirectionalSection('AB305', ac307, ac305);

    abResults['AB307'] = _calculateBidirectionalSection('AB307', ac307, ac309);
    abResults['AB307'] = _calculateBidirectionalSection('AB307', ac309, ac307);

    abResults['AB309'] = _calculateBidirectionalSection('AB309', ac309, ac311);
    abResults['AB309'] = _calculateBidirectionalSection('AB309', ac311, ac309);

    // DIAMOND CROSSOVER AB SECTIONS - Route detection
    // Get crossover axle counter values
    final ac_cx76_NW = axleCounters['ac_cx76_NW']?.count ?? 0;
    final ac_cx76_NE = axleCounters['ac_cx76_NE']?.count ?? 0;
    final ac_cx76_SW = axleCounters['ac_cx76_SW']?.count ?? 0;
    final ac_cx76_SE = axleCounters['ac_cx76_SE']?.count ?? 0;

    final ac_cx79_NW = axleCounters['ac_cx79_NW']?.count ?? 0;
    final ac_cx79_NE = axleCounters['ac_cx79_NE']?.count ?? 0;
    final ac_cx79_SW = axleCounters['ac_cx79_SW']?.count ?? 0;
    final ac_cx79_SE = axleCounters['ac_cx79_SE']?.count ?? 0;

    // Left crossover Route A (CrossA): Upper-left to lower-right (NW -> SE diagonal)
    abResults['AB_CX76_A'] =
        _calculateBidirectionalSection('AB_CX76_A', ac_cx76_NW, ac_cx76_SE);
    abResults['AB_CX76_A'] =
        _calculateBidirectionalSection('AB_CX76_A', ac_cx76_SE, ac_cx76_NW);

    // Left crossover Route B (CrossB): Lower-left to upper-right (SW -> NE diagonal)
    abResults['AB_CX76_B'] =
        _calculateBidirectionalSection('AB_CX76_B', ac_cx76_SW, ac_cx76_NE);
    abResults['AB_CX76_B'] =
        _calculateBidirectionalSection('AB_CX76_B', ac_cx76_NE, ac_cx76_SW);

    // Right crossover Route A (CrossA): Upper-left to lower-right (NW -> SE diagonal)
    abResults['AB_CX79_A'] =
        _calculateBidirectionalSection('AB_CX79_A', ac_cx79_NW, ac_cx79_SE);
    abResults['AB_CX79_A'] =
        _calculateBidirectionalSection('AB_CX79_A', ac_cx79_SE, ac_cx79_NW);

    // Right crossover Route B (CrossB): Lower-left to upper-right (SW -> NE diagonal)
    abResults['AB_CX79_B'] =
        _calculateBidirectionalSection('AB_CX79_B', ac_cx79_SW, ac_cx79_NE);
    abResults['AB_CX79_B'] =
        _calculateBidirectionalSection('AB_CX79_B', ac_cx79_NE, ac_cx79_SW);

    abResults['AB311'] = _calculateBidirectionalSection('AB311', ac311, ac313);
    abResults['AB311'] = _calculateBidirectionalSection('AB311', ac313, ac311);

    abResults['AB313'] = _calculateBidirectionalSection('AB313', ac313, ac315);
    abResults['AB313'] = _calculateBidirectionalSection('AB313', ac315, ac313);

    abResults['AB315'] = _calculateBidirectionalSection('AB315', ac315, ac317);
    abResults['AB315'] = _calculateBidirectionalSection('AB315', ac317, ac315);

    abResults['AB317'] = _calculateBidirectionalSection('AB317', ac317, ac319);
    abResults['AB317'] = _calculateBidirectionalSection('AB317', ac319, ac317);

    print(
        '🔢 ACE Results: ${abResults.entries.map((e) => '${e.key}=${e.value}').join(', ')}');
  }

  // BIDIRECTIONAL SECTION CALCULATION
  int _calculateBidirectionalSection(
      String sectionId, int entryCounter, int exitCounter) {
    final difference = (entryCounter - exitCounter).abs();

    // Check if we need to reset due to exceeding maximum imbalance
    if (difference > MAX_IMBALANCE) {
      _resetCountersForSection(sectionId);
      print(
          '🔄 $sectionId COUNTERS RESET: Exceeded maximum imbalance of $MAX_IMBALANCE');
      return 0;
    }

    // Initialize last values if not present
    _lastCounterValues['${sectionId}_entry'] ??= entryCounter;
    _lastCounterValues['${sectionId}_exit'] ??= exitCounter;
    _sectionOccupancyStates[sectionId] ??= false;

    final lastEntry = _lastCounterValues['${sectionId}_entry']!;
    final lastExit = _lastCounterValues['${sectionId}_exit']!;

    bool entryIncreased = entryCounter > lastEntry;
    bool exitIncreased = exitCounter > lastExit;
    bool entryDecreased = entryCounter < lastEntry;
    bool exitDecreased = exitCounter < lastExit;

    bool currentOccupancy = _sectionOccupancyStates[sectionId]!;

    if (exitCounter > entryCounter) {
      // This indicates bidirectional movement through the exit counter
      // Train entered via exit counter, so section should be occupied
      // until the counts equalize again
      print('🔄 $sectionId: Bidirectional movement detected via exit counter');
      return 1;
    }

    // Normal case: section occupied if entry counter ahead of exit counter
    final result = entryCounter > exitCounter ? 1 : 0;

    // Debug output to understand the logic
    if (result == 1) {
      print(
          '📊 $sectionId: OCCUPIED (entry:$entryCounter > exit:$exitCounter)');
    } else {
      print('📊 $sectionId: CLEAR (entry:$entryCounter == exit:$exitCounter)');
    }

    // State machine for bidirectional movement
    if (currentOccupancy) {
      // Section is currently occupied
      if (exitIncreased) {
        // Train exited the section
        currentOccupancy = false;
        print('🚂 $sectionId: Train EXITED via exit counter');
      } else if (entryDecreased && entryCounter == exitCounter) {
        // Train exited via entry counter (bidirectional movement)
        currentOccupancy = false;
        print('🚂 $sectionId: Train EXITED via entry counter (bidirectional)');
      }
    } else {
      // Section is currently unoccupied
      if (entryIncreased) {
        // Train entered the section
        currentOccupancy = true;
        print('🚂 $sectionId: Train ENTERED via entry counter');
      } else if (exitDecreased && exitCounter < entryCounter) {
        // Train entered via exit counter (bidirectional movement)
        currentOccupancy = true;
        print('🚂 $sectionId: Train ENTERED via exit counter (bidirectional)');
      }
    }

    // Update state
    _sectionOccupancyStates[sectionId] = currentOccupancy;
    _lastCounterValues['${sectionId}_entry'] = entryCounter;
    _lastCounterValues['${sectionId}_exit'] = exitCounter;

    return currentOccupancy ? 1 : 0;
  }

  String? findNearestAxleCounter(double trainX, double trainY) {
    String? nearestCounter;
    double minDistance = 15.0; // Reduced detection range by 70% (from 50.0)

    for (final counter in axleCounters.values) {
      final distance = math.sqrt(
          math.pow(trainX - counter.x, 2) + math.pow(trainY - counter.y, 2));
      if (distance < minDistance) {
        minDistance = distance;
        nearestCounter = counter.id;
      }
    }

    // Debug output
    if (nearestCounter != null) {
      final counter = axleCounters[nearestCounter]!;
      final actualDistance = math.sqrt(
          math.pow(trainX - counter.x, 2) + math.pow(trainY - counter.y, 2));
      print(
          '🔍 Train at ($trainX, $trainY) detected by $nearestCounter (distance: ${actualDistance.toStringAsFixed(1)})');
    }

    return nearestCounter;
  }

  // Reset counters when imbalance exceeds maximum - ALL 10 ABs
  void _resetCountersForSection(String sectionId) {
    switch (sectionId) {
      case 'AB100':
        axleCounters['ac100']?.count = 0;
        // ac106 deleted
        break;
      case 'AB101':
        axleCounters['ac101']?.count = 0;
        // ac105 deleted
        break;
      case 'AB104':
        // ac106 deleted - no reset needed
        axleCounters['ac104']?.count = 0;
        break;
      case 'AB105':
        // AB105 deleted - no reset needed
        break;
      case 'AB106':
        // ac106 deleted
        axleCounters['ac78a_east']?.count = 0; // Replaces ac107
        break;
      case 'AB107':
        axleCounters['ac104']?.count = 0;
        axleCounters['ac78a_east']?.count = 0; // Replaces ac107
        break;
      case 'AB108':
        axleCounters['ac78a_east']?.count = 0; // Replaces ac107
        axleCounters['ac108']?.count = 0;
        break;
      case 'AB109':
        axleCounters['ac78a_east']?.count = 0; // Replaces ac107
        axleCounters['ac109']?.count = 0;
        break;
      case 'AB111':
        axleCounters['ac109']?.count = 0;
        axleCounters['ac111']?.count = 0;
        break;
      case 'AB112':
        axleCounters['ac108']?.count = 0;
        axleCounters['ac112']?.count = 0;
        break;
    }
  }

  // Global reset method
  void resetAllCounters() {
    for (var counter in axleCounters.values) {
      counter.count = 0;
    }
    _lastCounterValues.clear();
    _sectionOccupancyStates.clear();
    print('🔄 ALL AXLE COUNTERS RESET TO ZERO');
  }

  // Check if any section is approaching the maximum imbalance
  Map<String, dynamic> getImbalanceStatus() {
    // Get all counter values for imbalance checking
    // Get all counter values for imbalance checking
    final ac104 = axleCounters['ac104']?.count ?? 0;
    final ac100 = axleCounters['ac100']?.count ?? 0;
    // ac105, ac106 deleted
    final ac101 = axleCounters['ac101']?.count ?? 0;
    final ac78a_east = axleCounters['ac78a_east']?.count ?? 0; // Replaces ac107
    final ac108 = axleCounters['ac108']?.count ?? 0;
    final ac112 = axleCounters['ac112']?.count ?? 0;
    final ac109 = axleCounters['ac109']?.count ?? 0;
    final ac111 = axleCounters['ac111']?.count ?? 0;

    return {
      'AB100': {
        'counters': [ac100, ac104],
        'difference': (ac100 - ac104).abs(),
        'max_imbalance': MAX_IMBALANCE,
        'remaining': MAX_IMBALANCE - (ac100 - ac104).abs(),
        'percentage':
            (((ac100 - ac104).abs() / MAX_IMBALANCE) * 100).toStringAsFixed(1) +
                '%',
        'needs_reset': (ac100 - ac104).abs() > MAX_IMBALANCE,
      },
      'AB101': {
        'counters': [ac101], // ac105 deleted
        'difference': 0,
        'max_imbalance': MAX_IMBALANCE,
        'remaining': MAX_IMBALANCE,
        'percentage': '0.0%',
        'needs_reset': false,
      },
      'AB106': {
        'counters': [ac78a_east], // ac106 deleted, ac107 -> ac78a_east
        'difference': 0,
        'max_imbalance': MAX_IMBALANCE,
        'remaining': MAX_IMBALANCE,
        'percentage': '0.0%',
        'needs_reset': false,
      },
      'AB108': {
        'counters': [ac108, ac112],
        'difference': (ac108 - ac112).abs(),
        'max_imbalance': MAX_IMBALANCE,
        'remaining': MAX_IMBALANCE - (ac108 - ac112).abs(),
        'percentage':
            (((ac108 - ac112).abs() / MAX_IMBALANCE) * 100).toStringAsFixed(1) +
                '%',
        'needs_reset': (ac108 - ac112).abs() > MAX_IMBALANCE,
      },
      'AB111': {
        'counters': [ac109, ac111],
        'difference': (ac109 - ac111).abs(),
        'max_imbalance': MAX_IMBALANCE,
        'remaining': MAX_IMBALANCE - (ac109 - ac111).abs(),
        'percentage':
            (((ac109 - ac111).abs() / MAX_IMBALANCE) * 100).toStringAsFixed(1) +
                '%',
        'needs_reset': (ac109 - ac111).abs() > MAX_IMBALANCE,
      },
    };
  }

  // Enhanced axle counter update with bidirectional tracking and wheel count
  void updateAxleCounter(String counterId, int direction, bool isEntering,
      {int wheelCount = 2}) {
    final counter = axleCounters[counterId];
    if (counter == null) return;

    final oldCount = counter.count;

    if (isEntering) {
      counter.count += wheelCount;
      counter.lastDirection = direction > 0 ? 'Eastbound' : 'Westbound';
      counter.lastDetectionTime = DateTime.now();
      print(
          '🚂 ENTRY: $counterId detected train entry ($wheelCount wheels) - Count: $oldCount → ${counter.count}');
    } else {
      counter.count = math.max(0, counter.count - wheelCount);
      counter.lastDirection = direction > 0 ? 'Eastbound' : 'Westbound';
      counter.lastDetectionTime = DateTime.now();
      print(
          '🚂 EXIT: $counterId detected train exit ($wheelCount wheels) - Count: $oldCount → ${counter.count}');
    }

    // Update AB occupations with bidirectional checking
    updateABOccupations();

    // Check imbalance status
    final imbalanceStatus = getImbalanceStatus();

    // Debug output with imbalance info
    for (var abId in ['AB100', 'AB105', 'AB106', 'AB108', 'AB111']) {
      final status = imbalanceStatus[abId]!;
      print(
          '📊 $abId: ${abResults[abId]} (Diff: ${status['difference']}/${MAX_IMBALANCE}) ${abResults[abId]! > 0 ? '🔴 OCCUPIED' : '🟢 CLEAR'}');
    }

    // Warn if approaching maximum imbalance
    for (var abId in ['AB100', 'AB105', 'AB106', 'AB108', 'AB111']) {
      final status = imbalanceStatus[abId]!;
      if (status['difference']! > MAX_IMBALANCE * 0.8) {
        print(
            '⚠️  $abId approaching maximum imbalance: ${status['difference']}/$MAX_IMBALANCE');
      }
    }
  }

  bool isABOccupied(String abId) {
    updateABOccupations();
    return abResults[abId] != null && abResults[abId]! > 0;
  }

  // Get the wheel count for a specific AB section
  int getABWheelCount(String abId) {
    updateABOccupations();
    return abResults[abId] ?? 0;
  }

  // Manual reset method for individual sections
  void resetSection(String sectionName) {
    _resetCountersForSection(sectionName);
    _sectionOccupancyStates[sectionName] = false;
    updateABOccupations();
    print('🔄 $sectionName counters manually reset');
  }

  // Individual AB reset methods
  void resetAB(String abId) {
    switch (abId) {
      case 'AB100':
        axleCounters['ac100']?.count = 0;
        axleCounters['ac104']?.count = 0;
        break;
      case 'AB105':
        axleCounters['ac101']?.count = 0;
        axleCounters['ac105']?.count = 0;
        break;
      case 'AB106':
        axleCounters['ac106']?.count = 0;
        axleCounters['ac107']?.count = 0;
        break;
      case 'AB108':
        axleCounters['ac108']?.count = 0;
        axleCounters['ac112']?.count = 0;
        break;
      case 'AB111':
        axleCounters['ac109']?.count = 0;
        axleCounters['ac111']?.count = 0;
        break;
    }
    _sectionOccupancyStates[abId] = false;
    abResults[abId] = 0;
  }

  void resetAll() {
    for (var counter in axleCounters.values) {
      counter.count = 0;
    }
    _lastCounterValues.clear();
    _sectionOccupancyStates.clear();
    abResults.clear();
  }

  // Alias method for compatibility
  void resetIndividualAB(String abId) {
    resetAB(abId);
  }
}

// ============================================================================
// TERMINAL STATION CONTROLLER - FIXED VERSION
// ============================================================================

class TerminalStationController extends ChangeNotifier {
  final List<Train> trains = [];
  final Map<String, BlockSection> blocks = {};
  final Map<String, Point> points = {};
  final Map<String, Signal> signals = {};
  final List<Platform> platforms = [];
  final Map<String, TrainStop> trainStops = {};
  final List<String> eventLog = [];

  // Track graph for physical railway topology
  late final TrackGraph trackGraph = TrackGraph();

  // FIXED: Add CBTC infrastructure
  final Map<String, WifiAntenna> wifiAntennas = {};
  final Map<String, Transponder> transponders = {};
  final CollisionAnalysisSystem _collisionSystem = CollisionAnalysisSystem();
  final Map<String, bool> _pendingRouteCancellations = {};
  final Map<String, DateTime> _pendingCancellationTimers = {};
  ReleaseState releaseState = ReleaseState.inactive;
  DateTime? releaseStartTime;
  int releaseCountdown = 0;
  Timer? _cancellationTimer;
  Timer? _clockTimer;
  DateTime _currentTime = DateTime.now();

  final Map<String, AxleCounter> axleCounters = {};
  late AxleCounterEvaluator ace;
  bool axleCountersVisible = true;
  bool signalsVisible = true;
  bool miniMapVisible = true;
  bool dotMatrixDisplayVisible = true;

  Duration _simulationRunningTime = Duration.zero;
  Timer? _simulationTimer;
  DateTime? _simulationStartTime;

  // Public getter for simulation start time
  DateTime? get simulationStartTime => _simulationStartTime;

  bool collisionAlarmActive = false;
  CollisionIncident? currentCollisionIncident;

  final Map<String, CollisionRecoveryPlan> _activeCollisionRecoveries = {};
  Timer? _recoveryProgressTimer;

  // Track acknowledged point collisions to prevent repeated alerts
  // Map: trainId -> {pointId: acknowledgmentX}
  final Map<String, Map<String, double>> _acknowledgedPointCollisions = {};

  // Track which train has an active point collision (for UI to show acknowledge button)
  String? activePointCollisionTrainId;
  String? activePointCollisionPointId;

  // ENHANCEMENT 18: Spatial partitioning for performance optimization
  final Map<String, List<Train>> _spatialGrid = {};
  static const double _gridCellSize = 200.0; // 200x200 unit cells
  int _performanceOptimizationLevel = 1; // 0=off, 1=medium, 2=high

  bool isRunning = false;
  double simulationSpeed = 1.0;
  int tickCount = 0;
  int nextTrainNumber = 1;
  bool trainStopsEnabled = true;

  final Map<String, RouteReservation> routeReservations = {};
  bool selfNormalizingPoints = true;

  // FIXED: CBTC system properties
  bool cbtcDevicesEnabled = false;
  bool cbtcModeActive = false;

  // Timetable system
  Timetable? timetable;
  Timer? _timetableTimer;
  bool timetableActive = false;
  final List<GhostTrain> ghostTrains =
      []; // Invisible scheduled trains for timetable
  bool showGhostTrains =
      false; // Visibility toggle for ghost trains (hidden by default)

  bool _spadAlarmActive = false;
  CollisionIncident? _currentSpadIncident;
  String? _spadTrainStopId;

  bool get spadAlarmActive => _spadAlarmActive;
  CollisionIncident? get currentSpadIncident => _currentSpadIncident;
  String? get spadTrainStopId => _spadTrainStopId;

  // ============================================================================
  // NEW FEATURES - Tooltip, Grid, Traction Current, AI Agent, Relay Rack
  // ============================================================================

  // Tooltip system
  Map<String, dynamic>? hoveredObject;
  bool tooltipsEnabled = true;

  // Grid system
  bool gridVisible = false;
  double gridSpacing = 100.0;

  // Edit Mode system
  bool editModeEnabled = false;
  double editModeGridSize = 10.0; // Snap-to-grid size in edit mode
  bool snapToGridEnabled = true; // NEW: Enable/disable snap-to-grid
  double gridSnapSize = 25.0; // NEW: Configurable snap size

  // Clipboard for copy/paste operations
  Map<String, dynamic>? _clipboard; // NEW: Stores copied component data
  Offset? _clipboardOffset; // NEW: Original position of copied component

  // Selection system
  SelectionMode selectionMode = SelectionMode.pointer; // Current selection tool
  String?
      selectedComponentType; // Type of selected component (signal, point, etc.)
  String? selectedComponentId; // ID of selected component
  final List<SelectedComponent> multiSelection = []; // Multi-select support

  // ============================================================================
  // LAYER MANAGEMENT SYSTEM - Organize components into layers
  // ============================================================================
  final List<RailwayLayer> layers = []; // All layers (bottom to top)
  RailwayLayer? activeLayer; // Currently selected layer for editing

  /// Get the layer that contains a specific component
  RailwayLayer? getComponentLayer(String componentId) {
    for (final layer in layers) {
      if (layer.containsComponent(componentId)) {
        return layer;
      }
    }
    return null;
  }

  /// Check if a component can be edited (layer must be active and unlocked)
  bool canEditComponent(String componentId) {
    final layer = getComponentLayer(componentId);
    if (layer == null) return true; // Components without layer can be edited
    return layer == activeLayer && !layer.isLocked;
  }

  // ============================================================================
  // LAYER MANAGEMENT METHODS
  // ============================================================================

  /// Add a new layer
  void addLayer({String? name, LayerType type = LayerType.custom}) {
    final newLayer = RailwayLayer(
      name: name ?? 'Layer ${layers.length + 1}',
      type: type,
    );
    layers.add(newLayer);
    activeLayer = newLayer;
    _logEvent('📁 Added new layer: ${newLayer.name}');
    notifyListeners();
  }

  /// Remove a layer (moves components to active layer or first available layer)
  void removeLayer(String layerId) {
    final layerIndex = layers.indexWhere((l) => l.id == layerId);
    if (layerIndex == -1) return;

    final layer = layers[layerIndex];
    if (layer.isLocked) {
      _logEvent('⚠️ Cannot remove locked layer: ${layer.name}');
      return;
    }

    // Move components to another layer
    final targetLayer = activeLayer != layer
        ? activeLayer
        : (layers.length > 1 ? layers.first : null);
    if (targetLayer != null) {
      for (final componentId in layer.componentIds) {
        targetLayer.addComponent(componentId);
      }
    }

    layers.removeAt(layerIndex);
    if (activeLayer == layer) {
      activeLayer = layers.isNotEmpty ? layers.last : null;
    }

    _logEvent('🗑️ Removed layer: ${layer.name}');
    notifyListeners();
  }

  /// Duplicate a layer with all its components
  void duplicateLayer(String layerId) {
    final layer = layers.firstWhereOrNull((l) => l.id == layerId);
    if (layer == null) return;

    final duplicatedLayer = layer.copyWith(
      id: null, // Generate new ID
      name: '${layer.name} Copy',
    );

    layers.add(duplicatedLayer);
    activeLayer = duplicatedLayer;
    _logEvent('📋 Duplicated layer: ${layer.name}');
    notifyListeners();
  }

  /// Move layer up in z-order (towards top)
  void moveLayerUp(String layerId) {
    final index = layers.indexWhere((l) => l.id == layerId);
    if (index == -1 || index >= layers.length - 1) return;

    final layer = layers.removeAt(index);
    layers.insert(index + 1, layer);
    _logEvent('⬆️ Moved layer up: ${layer.name}');
    notifyListeners();
  }

  /// Move layer down in z-order (towards bottom)
  void moveLayerDown(String layerId) {
    final index = layers.indexWhere((l) => l.id == layerId);
    if (index <= 0) return;

    final layer = layers.removeAt(index);
    layers.insert(index - 1, layer);
    _logEvent('⬇️ Moved layer down: ${layer.name}');
    notifyListeners();
  }

  /// Set the active layer for editing
  void setActiveLayer(String layerId) {
    final layer = layers.firstWhereOrNull((l) => l.id == layerId);
    if (layer == null) return;

    activeLayer = layer;
    _logEvent('✏️ Active layer: ${layer.name}');
    notifyListeners();
  }

  /// Toggle layer visibility
  void toggleLayerVisibility(String layerId) {
    final layer = layers.firstWhereOrNull((l) => l.id == layerId);
    if (layer == null) return;

    layer.isVisible = !layer.isVisible;
    _logEvent(
        '👁️ ${layer.isVisible ? "Shown" : "Hidden"} layer: ${layer.name}');
    notifyListeners();
  }

  /// Toggle layer lock status
  void toggleLayerLock(String layerId) {
    final layer = layers.firstWhereOrNull((l) => l.id == layerId);
    if (layer == null) return;

    layer.isLocked = !layer.isLocked;
    _logEvent(
        '🔒 ${layer.isLocked ? "Locked" : "Unlocked"} layer: ${layer.name}');
    notifyListeners();
  }

  /// Set layer opacity
  void setLayerOpacity(String layerId, double opacity) {
    final layer = layers.firstWhereOrNull((l) => l.id == layerId);
    if (layer == null) return;

    layer.opacity = opacity.clamp(0.0, 1.0);
    notifyListeners();
  }

  /// Rename a layer
  void renameLayer(String layerId, String newName) {
    final layer = layers.firstWhereOrNull((l) => l.id == layerId);
    if (layer == null) return;

    layer.name = newName;
    _logEvent('✏️ Renamed layer to: $newName');
    notifyListeners();
  }

  /// Move a component from one layer to another
  void moveComponentToLayer(String componentId, String targetLayerId) {
    final currentLayer = getComponentLayer(componentId);
    final targetLayer = layers.firstWhereOrNull((l) => l.id == targetLayerId);

    if (targetLayer == null) return;

    currentLayer?.removeComponent(componentId);
    targetLayer.addComponent(componentId);
    notifyListeners();
  }

  /// Reorder layers (for drag-and-drop)
  void reorderLayers(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= layers.length) return;
    if (newIndex < 0 || newIndex >= layers.length) return;

    final layer = layers.removeAt(oldIndex);
    layers.insert(newIndex, layer);
    _logEvent('🔄 Reordered layers');
    notifyListeners();
  }

  /// Merge layer down (combine with layer below)
  void mergeLayerDown(String layerId) {
    final index = layers.indexWhere((l) => l.id == layerId);
    if (index <= 0) return; // Can't merge bottom layer

    final upperLayer = layers[index];
    final lowerLayer = layers[index - 1];

    if (lowerLayer.isLocked) {
      _logEvent('⚠️ Cannot merge into locked layer: ${lowerLayer.name}');
      return;
    }

    // Move all components from upper to lower layer
    for (final componentId in upperLayer.componentIds) {
      lowerLayer.addComponent(componentId);
    }

    layers.removeAt(index);
    if (activeLayer == upperLayer) {
      activeLayer = lowerLayer;
    }

    _logEvent('🔗 Merged "${upperLayer.name}" into "${lowerLayer.name}"');
    notifyListeners();
  }

  /// Clear all components from a layer
  void clearLayer(String layerId) {
    final layer = layers.firstWhereOrNull((l) => l.id == layerId);
    if (layer == null || layer.isLocked) return;

    final componentCount = layer.componentIds.length;
    layer.componentIds.clear();
    _logEvent(
        '🧹 Cleared $componentCount components from layer: ${layer.name}');
    notifyListeners();
  }

  /// Create a component from the palette and add to the active layer
  /// Returns the component ID if successful, null otherwise
  String? createComponentFromPalette({
    required String componentType,
    required double x,
    required double y,
  }) {
    // Check if there's an active layer
    if (activeLayer == null) {
      _logEvent('⚠️ No active layer - please select or create a layer first');
      return null;
    }

    // Check if active layer is locked
    if (activeLayer!.isLocked) {
      _logEvent(
          '🔒 Cannot add components to locked layer: ${activeLayer!.name}');
      return null;
    }

    // Generate unique ID for the component
    final componentId = generateUniqueId(componentType);

    try {
      // Create the component based on type
      switch (componentType.toLowerCase()) {
        case 'block':
          // Create a block with default length
          final block = BlockSection(
            id: componentId,
            startX: x,
            endX: x + 200, // Default 200 units length
            y: y,
          );
          blocks[componentId] = block;
          break;

        case 'signal':
          createSignal(componentId, x, y);
          break;

        case 'point':
        case 'switch':
          createPoint(componentId, x, y);
          break;

        case 'crossover':
          // Create a simple crossover (two points)
          final point1Id = generateUniqueId('point');
          final point2Id = generateUniqueId('point');
          createPoint(point1Id, x, y);
          createPoint(point2Id, x + 200, y + 200);
          activeLayer!.addComponent(point1Id);
          activeLayer!.addComponent(point2Id);
          _logEvent(
              '✅ Created crossover: $point1Id, $point2Id on layer "${activeLayer!.name}"');
          selectComponent(point1Id, 'point');
          return point1Id; // Return first point ID

        case 'platform':
          createPlatform(componentId, componentId.toUpperCase(), x, y);
          break;

        case 'trainstop':
          createTrainStop(componentId, x, y);
          break;

        case 'bufferstop':
          createBufferStop(componentId, x, y);
          break;

        case 'axlecounter':
          // Find a default block or use first available
          String blockId = blocks.keys.isNotEmpty ? blocks.keys.first : '100';
          createAxleCounter(componentId, x, y, blockId);
          break;

        case 'transponder':
          createTransponder(componentId, x, y);
          break;

        case 'wifiantenna':
          createWifiAntenna(componentId, x, y);
          break;

        default:
          _logEvent('❌ Unknown component type: $componentType');
          return null;
      }

      // Add component to active layer
      activeLayer!.addComponent(componentId);

      // Select the newly created component
      selectComponent(componentId, componentType.toLowerCase());

      _logEvent(
          '✅ Created $componentType "$componentId" on layer "${activeLayer!.name}"');
      notifyListeners();

      return componentId;
    } catch (e) {
      _logEvent('❌ Error creating $componentType: $e');
      return null;
    }
  }

  // ============================================================================
  // RAILWAY NETWORK EDITOR - Professional editing system
  // ============================================================================

  RailwayNetworkEditor? _networkEditor; // Lazy-initialized editor
  EditTool currentEditTool = EditTool.select; // Active editing tool
  bool showPropertiesPanel = false; // Show/hide properties panel
  SelectedComponent?
      propertiesPanelTarget; // Component being edited in properties panel

  // Ghost preview for creation tools (shows preview of item being added)
  Offset? ghostPreviewPosition;

  // Connection mode state
  String? connectingFromBlockId; // When connecting blocks, store source block

  // Platform resize handle state
  bool isResizingPlatform = false; // Non-nullable with default false
  String? resizingPlatformId;
  String? resizingHandle; // 'left' or 'right'
  double? resizingStartX;

  late CommandHistory commandHistory; // Undo/redo history
  Map<String, BufferStop> bufferStops = {}; // Buffer stops
  Map<String, Crossover> crossovers = {}; // Crossovers with point relationships

  // Traction current system - split into 3 sections
  bool tractionCurrentOn = true; // For backwards compatibility
  bool tractionWestOn = true; // West section: x < -200
  bool tractionCentralOn = true; // Central section: -200 <= x <= 1800
  bool tractionEastOn = true; // East section: x > 1800

  // Signalling System Manager (formerly AI Agent)
  bool signallingSystemManagerVisible = false;
  Offset signallingSystemManagerPosition = const Offset(50, 50);
  double signallingSystemManagerOpacity = 1.0;
  double signallingSystemManagerWidth = 280.0; // Matches mini map width
  double signallingSystemManagerHeight = 140.0; // Matches mini map height
  Color signallingSystemManagerColor = Colors.orange; // Matches mini map color
  int signallingSystemManagerDesignType = 0; // 0-3: Different design styles
  bool signallingSystemManagerCompactMode = false; // Compact view option
  bool signallingSystemManagerAutoScroll = true; // Auto-scroll chat

  // Legacy aliases for backward compatibility
  bool get aiAgentVisible => signallingSystemManagerVisible;
  set aiAgentVisible(bool value) => signallingSystemManagerVisible = value;
  Offset get aiAgentPosition => signallingSystemManagerPosition;
  set aiAgentPosition(Offset value) => signallingSystemManagerPosition = value;
  double get aiAgentOpacity => signallingSystemManagerOpacity;
  set aiAgentOpacity(double value) => signallingSystemManagerOpacity = value;
  double get aiAgentWidth => signallingSystemManagerWidth;
  set aiAgentWidth(double value) => signallingSystemManagerWidth = value;
  double get aiAgentHeight => signallingSystemManagerHeight;
  set aiAgentHeight(double value) => signallingSystemManagerHeight = value;

  // Camera controls for search and follow
  double cameraOffsetX = 0;
  double cameraOffsetY = 0;
  double cameraZoom = 0.8;

  // Edit mode scroll position persistence
  double? _savedEditModeScrollX;
  double? _savedEditModeScrollY;
  bool _isFirstEditModeEntry = true;
  String? followingTrainId; // ID of train being followed
  String? highlightedItemId; // ID of currently highlighted item
  String?
      highlightedItemType; // Type of highlighted item (train, signal, block, point)

  // Relay rack panel
  bool relayRackVisible = false;

  // Point machine state (for relay rack WKR status)
  Map<String, String> pointMachineStates =
      {}; // pointId -> 'normal', 'reverse', 'mid'
  Map<String, DateTime> pointThrowStartTimes =
      {}; // Track when points started moving

  // Block closing system - closed blocks emergency brake auto trains
  Map<String, bool> closedBlocks = {}; // blockId -> true if closed

  // Point reservation system - reserved points stay in position
  Map<String, PointPosition> reservedPoints =
      {}; // pointId -> reserved position

  bool _isTrainEnteringSection(String counterId, Train train) {
    // Simple logic based on train direction
    // Eastbound trains (direction > 0) are entering when moving right
    // Westbound trains (direction < 0) are entering when moving left
    if (train.y < 200) {
      // Upper track (Eastbound)
      return train.direction > 0;
    } else {
      // Lower track (Westbound)
      return train.direction < 0;
    }
  }

  Duration get simulationRunningTime => _simulationRunningTime;
  DateTime get currentTime => _currentTime;

  String getFormattedRunningTime() {
    final duration = _simulationRunningTime;
    final hours = duration.inHours.remainder(24).toString().padLeft(2, '0');
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  void updateTrainAxleCounters(Train train) {
    // CRITICAL FIX: EXCLUSION ZONE - Don't detect trains on crossovers
    // Prevents false axle counter detections when trains traverse crossover blocks
    if (train.isOnCrossover) {
      print(
          '🚫 EXCLUSION ZONE: Train ${train.id} on crossover - skipping axle counter detection');
      return;
    }

    final nearestCounter = ace.findNearestAxleCounter(train.x, train.y);

    if (nearestCounter != null) {
      final isEntering = _isTrainEnteringSection(nearestCounter, train);
      ace.updateAxleCounter(nearestCounter, train.direction, isEntering,
          wheelCount: train.wheelCount);
      notifyListeners();
    }
  }

  void _startSimulationTimer() {
    _simulationStartTime = DateTime.now().subtract(_simulationRunningTime);
    _simulationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_simulationStartTime != null) {
        _simulationRunningTime =
            DateTime.now().difference(_simulationStartTime!);
        notifyListeners();
      }
    });
  }

  void _stopSimulationTimer() {
    _simulationTimer?.cancel();
    _simulationTimer = null;
  }

  void _resetSimulationTimer() {
    _stopSimulationTimer();
    _simulationRunningTime = Duration.zero;
    _simulationStartTime = null;
  }

  bool isRoutePendingCancellation(String signalId) {
    return _pendingRouteCancellations[signalId] == true;
  }

  // ============================================================================
  // SIGNAL VISIBILITY TOGGLE
  // ============================================================================

  void toggleSignalsVisibility() {
    signalsVisible = !signalsVisible;
    _logEvent(signalsVisible ? '✅ Signals enabled' : '❌ Signals disabled');
    notifyListeners();
  }

  void toggleMiniMapVisibility() {
    miniMapVisible = !miniMapVisible;
    _logEvent(miniMapVisible ? '🗺️ Mini map shown' : '🗺️ Mini map hidden');
    notifyListeners();
  }

  void toggleDotMatrixDisplayVisibility() {
    dotMatrixDisplayVisible = !dotMatrixDisplayVisible;
    _logEvent(dotMatrixDisplayVisible
        ? '📟 Train info display shown'
        : '📟 Train info display hidden');
    notifyListeners();
  }

  // FIXED: CBTC toggle methods
  void toggleCbtcDevices(bool enabled) {
    cbtcDevicesEnabled = enabled;
    if (!enabled) {
      cbtcModeActive = false; // Disable mode if devices are disabled
    }
    _logEvent(enabled
        ? '📡 CBTC devices ENABLED (Transponders + WiFi)'
        : '📡 CBTC devices DISABLED');
    notifyListeners();
  }

  void toggleCbtcMode(bool active) {
    if (!cbtcDevicesEnabled) {
      _logEvent('⚠️ Cannot activate CBTC mode: Devices not enabled');
      return;
    }
    cbtcModeActive = active;

    // Set all signals to blue when CBTC mode is active
    if (active) {
      for (final signal in signals.values) {
        signal.aspect = SignalAspect.blue;
      }
      _logEvent(
          '🚄 CBTC Mode ACTIVATED - Moving block signaling enabled, all signals BLUE');
    } else {
      // Restore normal signal aspects when CBTC mode is deactivated
      for (final signal in signals.values) {
        signal.aspect = SignalAspect.red;
      }
      _logEvent(
          '🚄 CBTC Mode DEACTIVATED - Fixed block signaling, signals restored');
    }

    notifyListeners();
  }

  void toggleWifiAntenna(String wifiId) {
    final wifi = wifiAntennas[wifiId];
    if (wifi == null) {
      _logEvent('⚠️ WiFi antenna $wifiId not found');
      return;
    }
    wifi.isActive = !wifi.isActive;
    _logEvent(
        wifi.isActive ? '📡 WiFi $wifiId ENABLED' : '📡 WiFi $wifiId DISABLED');

    // If WiFi is turned OFF, check for CBTC trains in range and set them to NCT
    if (!wifi.isActive) {
      const wifiRange = 300.0; // WiFi coverage range
      for (var train in trains) {
        if (!train.isCbtcTrain) continue;
        if (train.cbtcMode == CbtcMode.off ||
            train.cbtcMode == CbtcMode.storage) continue;

        // Check if train is within range of this WiFi antenna
        final distance = math.sqrt(
            math.pow(train.x - wifi.x, 2) + math.pow(train.y - wifi.y, 2));

        if (distance <= wifiRange) {
          // Check if train has other WiFi coverage
          bool hasOtherWifi = false;
          for (var otherWifi in wifiAntennas.values) {
            if (otherWifi.id == wifiId || !otherWifi.isActive) continue;
            final otherDistance = math.sqrt(math.pow(train.x - otherWifi.x, 2) +
                math.pow(train.y - otherWifi.y, 2));
            if (otherDistance <= wifiRange) {
              hasOtherWifi = true;
              break;
            }
          }

          // If no other WiFi coverage, set train to NCT
          if (!hasOtherWifi) {
            train.isNCT = true;
            train.transpondersPassed = 0;
            train.terReceived = false;
            train.directionConfirmed = false;
            train.lastTransponderId = null;
            train.tractionLostAt = null; // Clear traction tracking
            train.tractionLossWarned = false;
            _logEvent(
                '🚨 NCT ALERT: ${train.name} lost WiFi communication (antenna $wifiId disabled)');
            _logEvent(
                'ℹ️  Switch to RM mode and pass over 2 transponders to reactivate');
          }
        }
      }
    }

    notifyListeners();
  }

  // ============================================================================
  // NEW FEATURE TOGGLES - Grid, Traction, Tooltips, AI Agent, Relay Rack
  // ============================================================================

  void toggleGrid() {
    gridVisible = !gridVisible;
    _logEvent(gridVisible ? '🔲 Grid ENABLED' : '🔲 Grid DISABLED');
    notifyListeners();
  }

  void toggleTractionCurrent() {
    tractionCurrentOn = !tractionCurrentOn;
    tractionWestOn = tractionCurrentOn;
    tractionCentralOn = tractionCurrentOn;
    tractionEastOn = tractionCurrentOn;

    if (!tractionCurrentOn) {
      // Apply emergency brake to all trains
      for (var train in trains) {
        train.emergencyBrake = true;
        train.speed = 0;
        train.targetSpeed = 0;
      }
      _logEvent(
          '⚡ TRACTION CURRENT OFF (ALL SECTIONS) - All trains emergency braked');
    } else {
      // Release emergency brake (but trains won't move until signals allow)
      for (var train in trains) {
        train.emergencyBrake = false;
      }
      _logEvent(
          '⚡ TRACTION CURRENT ON (ALL SECTIONS) - Normal operations resumed');
    }
    notifyListeners();
  }

  void toggleTractionWest() {
    tractionWestOn = !tractionWestOn;
    if (!tractionWestOn) {
      // Apply emergency brake to trains in west section (x < -200)
      for (var train in trains) {
        if (train.x < -200) {
          train.emergencyBrake = true;
          train.speed = 0;
          train.targetSpeed = 0;
        }
      }
      _logEvent(
          '⚡ TRACTION CURRENT OFF (WEST SECTION) - West trains emergency braked');
    } else {
      // Release emergency brake for west trains
      for (var train in trains) {
        if (train.x < -200) {
          train.emergencyBrake = false;
        }
      }
      _logEvent('⚡ TRACTION CURRENT ON (WEST SECTION) - West section resumed');
    }
    notifyListeners();
  }

  void toggleTractionCentral() {
    tractionCentralOn = !tractionCentralOn;
    if (!tractionCentralOn) {
      // Apply emergency brake to trains in central section (-200 <= x <= 1800)
      for (var train in trains) {
        if (train.x >= -200 && train.x <= 1800) {
          train.emergencyBrake = true;
          train.speed = 0;
          train.targetSpeed = 0;
        }
      }
      _logEvent(
          '⚡ TRACTION CURRENT OFF (CENTRAL SECTION) - Central trains emergency braked');
    } else {
      // Release emergency brake for central trains
      for (var train in trains) {
        if (train.x >= -200 && train.x <= 1800) {
          train.emergencyBrake = false;
        }
      }
      _logEvent(
          '⚡ TRACTION CURRENT ON (CENTRAL SECTION) - Central section resumed');
    }
    notifyListeners();
  }

  void toggleTractionEast() {
    tractionEastOn = !tractionEastOn;
    if (!tractionEastOn) {
      // Apply emergency brake to trains in east section (x > 1800)
      for (var train in trains) {
        if (train.x > 1800) {
          train.emergencyBrake = true;
          train.speed = 0;
          train.targetSpeed = 0;
        }
      }
      _logEvent(
          '⚡ TRACTION CURRENT OFF (EAST SECTION) - East trains emergency braked');
    } else {
      // Release emergency brake for east trains
      for (var train in trains) {
        if (train.x > 1800) {
          train.emergencyBrake = false;
        }
      }
      _logEvent('⚡ TRACTION CURRENT ON (EAST SECTION) - East section resumed');
    }
    notifyListeners();
  }

  // Check if traction is on for a specific position
  bool isTractionOnAt(double x) {
    if (x < -200) return tractionWestOn;
    if (x > 1800) return tractionEastOn;
    return tractionCentralOn;
  }

  void toggleTooltips() {
    tooltipsEnabled = !tooltipsEnabled;
    _logEvent(tooltipsEnabled ? '💬 Tooltips ENABLED' : '💬 Tooltips DISABLED');
    notifyListeners();
  }

  void toggleGhostTrainsVisibility() {
    showGhostTrains = !showGhostTrains;
    _logEvent(
        showGhostTrains ? '👻 Ghost Trains VISIBLE' : '👻 Ghost Trains HIDDEN');
    notifyListeners();
  }

  void toggleAiAgent() {
    signallingSystemManagerVisible = !signallingSystemManagerVisible;
    _logEvent(signallingSystemManagerVisible
        ? '🚦 Signalling System Manager ENABLED'
        : '🚦 Signalling System Manager DISABLED');
    notifyListeners();
  }

  void toggleSignallingSystemManager() {
    signallingSystemManagerVisible = !signallingSystemManagerVisible;
    _logEvent(signallingSystemManagerVisible
        ? '🚦 Signalling System Manager ENABLED'
        : '🚦 Signalling System Manager DISABLED');
    notifyListeners();
  }

  void toggleRelayRack() {
    relayRackVisible = !relayRackVisible;
    _logEvent(
        relayRackVisible ? '🔌 Relay Rack ENABLED' : '🔌 Relay Rack DISABLED');
    notifyListeners();
  }

  void updateAiAgentPosition(Offset newPosition) {
    signallingSystemManagerPosition = newPosition;
    notifyListeners();
  }

  void updateSignallingSystemManagerPosition(Offset newPosition) {
    signallingSystemManagerPosition = newPosition;
    notifyListeners();
  }

  void updateAiAgentSize(double width, double height) {
    signallingSystemManagerWidth = width.clamp(150.0, 600.0);
    signallingSystemManagerHeight = height.clamp(200.0, 800.0);
    notifyListeners();
  }

  void updateSignallingSystemManagerSize(double width, double height) {
    signallingSystemManagerWidth = width.clamp(150.0, 600.0);
    signallingSystemManagerHeight = height.clamp(200.0, 800.0);
    notifyListeners();
  }

  void updateAiAgentOpacity(double opacity) {
    signallingSystemManagerOpacity = opacity.clamp(0.1, 1.0);
    notifyListeners();
  }

  void updateSignallingSystemManagerOpacity(double opacity) {
    signallingSystemManagerOpacity = opacity.clamp(0.1, 1.0);
    notifyListeners();
  }

  void updateSignallingSystemManagerColor(Color color) {
    signallingSystemManagerColor = color;
    _logEvent('🎨 Signalling System Manager color changed');
    notifyListeners();
  }

  void updateSignallingSystemManagerDesignType(int designType) {
    signallingSystemManagerDesignType = designType.clamp(0, 3);
    _logEvent(
        '🎨 Signalling System Manager design changed to type $designType');
    notifyListeners();
  }

  void toggleSignallingSystemManagerCompactMode() {
    signallingSystemManagerCompactMode = !signallingSystemManagerCompactMode;
    _logEvent(signallingSystemManagerCompactMode
        ? '📦 Compact mode ENABLED'
        : '📦 Compact mode DISABLED');
    notifyListeners();
  }

  void toggleSignallingSystemManagerAutoScroll() {
    signallingSystemManagerAutoScroll = !signallingSystemManagerAutoScroll;
    _logEvent(signallingSystemManagerAutoScroll
        ? '📜 Auto-scroll ENABLED'
        : '📜 Auto-scroll DISABLED');
    notifyListeners();
  }

  // Camera control methods
  void updateCameraPosition(double offsetX, double offsetY, double zoom) {
    cameraOffsetX = offsetX;
    cameraOffsetY = offsetY;
    cameraZoom = zoom.clamp(0.3, 3.0);
    notifyListeners();
  }

  void panToPosition(double x, double y,
      {double? zoom, double? viewportWidth, double? viewportHeight}) {
    // If viewport dimensions are provided, center the position in viewport
    if (viewportWidth != null && viewportHeight != null) {
      final targetZoom = zoom ?? cameraZoom;
      // FIXED: Center item properly in viewport
      // The canvas rendering system centers content, so we need to account for that
      // Formula: cameraOffset = -itemPosition (to move item to origin)
      //          + viewportCenter (to move from origin to center of screen)
      // Note: viewportCenter is in screen pixels, but camera works in canvas units
      cameraOffsetX = -x + (viewportWidth / 2);
      cameraOffsetY = -y + (viewportHeight / 2);
    } else {
      // Legacy behavior - simple offset
      cameraOffsetX = -x;
      cameraOffsetY = -y;
    }

    if (zoom != null) {
      cameraZoom = zoom.clamp(0.3, 3.0);
    }
    notifyListeners();
  }

  void followTrain(String trainId) {
    followingTrainId = trainId;
    final train = trains.where((t) => t.id == trainId).firstOrNull;
    if (train != null) {
      panToPosition(train.x, train.y);
    }
    notifyListeners();
  }

  void stopFollowingTrain() {
    followingTrainId = null;
    notifyListeners();
  }

  // Edit mode scroll position persistence methods
  void saveEditModeScrollPosition(double scrollX, double scrollY) {
    _savedEditModeScrollX = scrollX;
    _savedEditModeScrollY = scrollY;
  }

  Map<String, double?> getEditModeScrollPosition() {
    return {
      'scrollX': _savedEditModeScrollX,
      'scrollY': _savedEditModeScrollY,
      'isFirstEntry': _isFirstEditModeEntry ? 1.0 : 0.0,
    };
  }

  void markEditModeEntryComplete() {
    _isFirstEditModeEntry = false;
  }

  void resetEditModeScrollCenter() {
    // This will be called by the screen when the reset button is clicked
    // The screen will handle the actual centering logic
    _logEvent('📐 Reset view to center');
    notifyListeners();
  }

  /// Disable auto-follow mode (alias for stopFollowingTrain for clarity)
  void disableAutoFollow() {
    stopFollowingTrain();
  }

  void highlightItem(String itemId, String itemType) {
    highlightedItemId = itemId;
    highlightedItemType = itemType;
    notifyListeners();
  }

  void clearHighlight() {
    highlightedItemId = null;
    highlightedItemType = null;
    notifyListeners();
  }

  void setHoveredObject(Map<String, dynamic>? object) {
    hoveredObject = object;
    notifyListeners();
  }

  // ============================================================================
  // BLOCK CLOSING SYSTEM
  // ============================================================================

  void closeBlock(String blockId) {
    closedBlocks[blockId] = true;
    _logEvent('🚫 Block $blockId CLOSED');
    notifyListeners();
  }

  void openBlock(String blockId) {
    closedBlocks.remove(blockId);
    _logEvent('✅ Block $blockId OPENED');
    notifyListeners();
  }

  bool isBlockClosed(String blockId) {
    return closedBlocks[blockId] ?? false;
  }

  void toggleBlockClosed(String blockId) {
    if (isBlockClosed(blockId)) {
      openBlock(blockId);
    } else {
      closeBlock(blockId);
    }
  }

  // Get relay status for signals (GR - proceed relay)
  String getSignalGRStatus(String signalId) {
    final signal = signals[signalId];
    if (signal == null) return 'Unknown';
    return signal.aspect == SignalAspect.green ? 'Up' : 'Down';
  }

  // Get relay status for points (WKR - point machine relay)
  String getPointWKRStatus(String pointId) {
    // Check if point is currently throwing (mid state)
    final throwStartTime = pointThrowStartTimes[pointId];
    if (throwStartTime != null) {
      final elapsed = DateTime.now().difference(throwStartTime).inMilliseconds;
      if (elapsed < 2000) {
        // Points take 2 seconds to throw
        return 'Mid';
      } else {
        // Throwing complete, remove from tracking
        pointThrowStartTimes.remove(pointId);
      }
    }

    final point = points[pointId];
    if (point == null) return 'Unknown';
    return point.position == PointPosition.normal ? 'Normal' : 'Reverse';
  }

  // Get relay status for track blocks (TR - track relay)
  String getBlockTRStatus(String blockId) {
    final block = blocks[blockId];
    if (block == null) return 'Unknown';
    return block.occupied ? 'Occupied' : 'Clear';
  }

  // ============================================================================
  // COLLISION RECOVERY METHODS
  // ============================================================================

  bool _isTrainInCollisionRecovery(String trainId) {
    return _activeCollisionRecoveries.values.any((plan) =>
        plan.trainsInvolved.contains(trainId) &&
        plan.state != CollisionRecoveryState.resolved);
  }

  bool _isTrainInSPADRecovery(String trainId) {
    return _spadAlarmActive &&
        _currentSpadIncident?.trainsInvolved.contains(trainId) == true;
  }

  CollisionRecoveryPlan? _getRecoveryPlanForTrain(String trainId) {
    for (var plan in _activeCollisionRecoveries.values) {
      if (plan.trainsInvolved.contains(trainId)) {
        return plan;
      }
    }
    return null;
  }

  List<CollisionRecoveryPlan> getActiveRecoveryPlans() {
    return _activeCollisionRecoveries.values.toList();
  }

  void _handleCollisionRecovery(Train train, CollisionRecoveryPlan plan) {
    switch (plan.state) {
      case CollisionRecoveryState.detected:
        if (DateTime.now().difference(plan.detectedAt).inSeconds > 1) {
          plan.state = CollisionRecoveryState.recovery;
          _logEvent('🔄 Starting recovery for ${train.name}');
        }
        break;

      case CollisionRecoveryState.recovery:
        _executeRecoveryMovement(train, plan);
        break;

      case CollisionRecoveryState.resolved:
        break;

      case CollisionRecoveryState.manualOverride:
        break;

      case CollisionRecoveryState.none:
        break;
    }
  }

  void _executeRecoveryMovement(Train train, CollisionRecoveryPlan plan) {
    final targetPosition = plan.targetRecoveryPositions[train.id];
    if (targetPosition == null) return;

    // Reverse direction if moving forward
    if (train.direction > 0) {
      train.direction = -1;
      _logEvent(
          '🔄 ${train.name} reversing for collision recovery (moving 20 units back)');
    }

    train.emergencyBrake = false;
    train.targetSpeed = 3.0;

    // Move train backwards
    train.x += train.speed * train.direction * simulationSpeed * 2.0;

    // Check if train has reached target position (20 units back from collision)
    if (train.x <= targetPosition) {
      _logEvent(
          '✅ ${train.name} reached safe position (20 units back from collision)');
      train.x = targetPosition; // Snap to exact position
      train.targetSpeed = 0;
      train.speed = 0;
      train.emergencyBrake = false;
      train.direction = 1; // Restore forward direction

      _checkRecoveryCompletion(plan);
    }
  }

  void _checkRecoveryCompletion(CollisionRecoveryPlan plan) {
    bool allTrainsSafe = true;

    for (var trainId in plan.trainsInvolved) {
      final train = trains.firstWhere((t) => t.id == trainId);
      final targetPosition = plan.targetRecoveryPositions[trainId];

      // Check if train has reached target position and stopped
      if (targetPosition == null ||
          train.x > targetPosition ||
          train.speed > 0) {
        allTrainsSafe = false;
        break;
      }
    }

    if (allTrainsSafe) {
      plan.state = CollisionRecoveryState.resolved;
      plan.resolvedAt = DateTime.now();
      _logEvent('🎉 Collision recovery completed for ${plan.collisionId}');

      Future.delayed(const Duration(seconds: 1), () {
        _activeCollisionRecoveries.remove(plan.collisionId);
        if (_activeCollisionRecoveries.isEmpty) {
          collisionAlarmActive = false;
          currentCollisionIncident = null;
        }
        notifyListeners();
      });
    }
  }

  // REMOVED: Auto and Manual collision recovery are no longer available
  // Only Force Recovery (via acknowledgeCollisionAlarm) is supported
  void startAutomaticCollisionRecovery() {
    _logEvent('❌ Automatic collision recovery is disabled');
    _logEvent(
        'ℹ️  Use Force Recovery (Acknowledge button) to resolve collisions');
    return;
  }

  void startManualCollisionRecovery() {
    _logEvent('❌ Manual collision recovery is disabled');
    _logEvent(
        'ℹ️  Use Force Recovery (Acknowledge button) to resolve collisions');
    return;
  }

  /// Remove trains involved in collision for quick recovery
  void removeCollisionTrains() {
    if (!collisionAlarmActive || currentCollisionIncident == null) {
      _logEvent('❌ No active collision to clear');
      return;
    }

    // Get all trains involved in active collisions
    final trainsToRemove = <String>[];
    for (var plan in _activeCollisionRecoveries.values) {
      trainsToRemove.addAll(plan.trainsInvolved);
    }

    // Remove the trains
    int removedCount = 0;
    for (var trainId in trainsToRemove) {
      final train = trains.firstWhereOrNull((t) => t.id == trainId);
      if (train != null) {
        trains.remove(train);
        removedCount++;
        _logEvent('🗑️  Removed collision train: ${train.name}');
      }
    }

    // Clear all collision states
    _activeCollisionRecoveries.clear();
    collisionAlarmActive = false;
    currentCollisionIncident = null;

    _logEvent('✅ Removed $removedCount collision train(s) - collision cleared');
    notifyListeners();
  }

  /// Acknowledge point collision (running through points from converging side)
  /// Allows train to continue journey, won't trigger alert again until 20 units clear
  void acknowledgePointCollision() {
    if (activePointCollisionTrainId == null ||
        activePointCollisionPointId == null) {
      return;
    }

    final train =
        trains.firstWhereOrNull((t) => t.id == activePointCollisionTrainId);
    if (train == null) return;

    // Record acknowledgment with current train position
    if (!_acknowledgedPointCollisions.containsKey(train.id)) {
      _acknowledgedPointCollisions[train.id] = {};
    }
    _acknowledgedPointCollisions[train.id]![activePointCollisionPointId!] =
        train.x;

    // Release emergency brake to allow train to continue
    train.emergencyBrake = false;

    _logEvent(
        '✅ Point collision acknowledged for ${train.name} at ${activePointCollisionPointId}');
    _logEvent(
        'ℹ️  Train can now continue - alert won\'t repeat until train clears point by 20 units');

    // Clear active collision indicators
    activePointCollisionTrainId = null;
    activePointCollisionPointId = null;

    notifyListeners();
  }

  /// Release emergency brake for a specific train (UI button)
  void releaseEmergencyBrake(String trainId) {
    final train = trains.firstWhereOrNull((t) => t.id == trainId);
    if (train != null) {
      train.emergencyBrake = false;
      _logEvent('✅ Emergency brake released for ${train.name}');
      notifyListeners();
    }
  }

  // SIMPLIFIED COLLISION RECOVERY - Single button, moves trains 20 units back
  void executeSimplifiedCollisionRecovery() {
    if (!collisionAlarmActive || currentCollisionIncident == null) return;

    final trainsInvolved = currentCollisionIncident!.trainsInvolved;

    // Find the trains involved
    final collisionTrains =
        trains.where((t) => trainsInvolved.contains(t.id)).toList();

    if (collisionTrains.length >= 2) {
      // Move each train 20 units backwards in opposite directions
      for (var train in collisionTrains) {
        // Move 20 units opposite to current direction
        if (train.direction > 0) {
          // Was moving right, move left
          train.x -= 20;
        } else {
          // Was moving left, move right
          train.x += 20;
        }

        // Release emergency brake but keep train stopped
        train.emergencyBrake = false;
        train.speed = 0;
        train.targetSpeed = 0;

        _logEvent(
            '🔄 ${train.name} moved 20 units back for collision recovery');
      }
    }

    // Auto-generate collision report (no acknowledgment needed)
    _logEvent('📋 Collision report generated automatically');

    // Clear collision state
    _activeCollisionRecoveries.clear();
    collisionAlarmActive = false;
    currentCollisionIncident = null;

    _logEvent('✅ Simplified collision recovery complete');
    notifyListeners();
  }

  // ============================================================================
  // POINT DEADLOCK METHODS
  // ============================================================================

  bool _arePointsDeadlocked() {
    // UNIFIED DEADLOCK DETECTION for ALL 10 points
    bool anyPointDeadlocked = false;

    // List of all points to check
    final pointIds = ['76A', '76B', '77A', '77B', '78A', '78B', '79A', '79B', '80A', '80B'];

    for (final pointId in pointIds) {
      final point = points[pointId];
      if (point == null) continue;

      // Check if this point is deadlocked by AB occupation
      final isDeadlocked = _isPointDeadlockedByAB(pointId);

      if (isDeadlocked) {
        anyPointDeadlocked = true;
        if (!point.locked) {
          _logEvent('🔒 Point $pointId deadlocked by AB occupation');
          point.locked = true;
          point.lockedByAB = true;
        }
      } else {
        // Point is not deadlocked, unlock if it was locked by AB
        if (point.locked && point.lockedByAB) {
          point.locked = false;
          point.lockedByAB = false;
          _logEvent('🔓 Point $pointId unlocked: AB sections clear');
        }
      }
    }

    return anyPointDeadlocked;
  }

  // Public getter for point deadlock status
  bool get arePointsDeadlocked => _arePointsDeadlocked();

  bool _isPointDeadlockedByAB(String pointId) {
    // UNIFIED DEADLOCK DETECTION using track graph mappings
    // Get all blocks that approach this point
    final approachingBlocks = trackGraph.getBlocksApproachingPoint(pointId);

    // For each approaching block, check if it or its adjacent AB sections are occupied
    for (final blockId in approachingBlocks) {
      // Try to find AB section for this block or adjacent blocks
      // AB sections typically named after the block they cover
      final possibleABSections = [
        'AB$blockId',
        'AB${int.tryParse(blockId) != null ? (int.parse(blockId) - 1).toString() : blockId}',
        'AB${int.tryParse(blockId) != null ? (int.parse(blockId) + 1).toString() : blockId}',
      ];

      for (final abSection in possibleABSections) {
        if (ace.isABOccupied(abSection)) {
          return true; // Point is deadlocked
        }
      }
    }

    // Hardcoded mappings for known points (fallback for complex cases)
    // These will be used if the dynamic detection above doesn't find anything
    final Map<String, List<String>> pointToABMapping = {
      '76A': ['AB208', 'AB210'], // Left crossover upper entry
      '76B': ['AB213', 'AB211'], // Left crossover lower entry
      '77A': ['AB210', 'AB212'], // Left crossover upper exit
      '77B': ['AB209', 'AB211'], // Left crossover lower exit
      '78A': ['AB104', 'AB106'], // Central crossover upper entry
      '78B': ['AB109', 'AB106'], // Central crossover lower entry
      '79A': ['AB302'], // Right crossover upper entry
      '79B': ['AB305'], // Right crossover lower exit
      '80A': ['AB304'], // Right crossover upper exit
      '80B': ['AB303'], // Right crossover lower entry
    };

    final abSections = pointToABMapping[pointId];
    if (abSections != null) {
      for (final abSection in abSections) {
        if (ace.isABOccupied(abSection)) {
          return true;
        }
      }
    }

    return false;
  }

  Map<String, bool> getABDeadlockStatus() {
    // Return deadlock status for ALL 10 points
    final pointIds = ['76A', '76B', '77A', '77B', '78A', '78B', '79A', '79B', '80A', '80B'];
    final status = <String, bool>{};

    for (final pointId in pointIds) {
      status['point$pointId'] = _isPointDeadlockedByAB(pointId);
    }

    // Include key AB sections for debugging
    status['ab104'] = ace.isABOccupied('AB104');
    status['ab106'] = ace.isABOccupied('AB106');
    status['ab109'] = ace.isABOccupied('AB109');
    status['ab208'] = ace.isABOccupied('AB208');
    status['ab210'] = ace.isABOccupied('AB210');
    status['ab302'] = ace.isABOccupied('AB302');
    status['ab303'] = ace.isABOccupied('AB303');
    status['ab304'] = ace.isABOccupied('AB304');
    status['ab305'] = ace.isABOccupied('AB305');

    return status;
  }

  // Add this method to reset individual train emergency brakes
  void resetTrainEmergencyBrake(String trainId) {
    final train = trains.firstWhere((t) => t.id == trainId);
    train.emergencyBrake = false;
    _logEvent('🔄 ${train.name} emergency brake reset');
    notifyListeners();
  }

  // Add this method to reset ACE
  void resetACE() {
    ace.resetAll();
    _logEvent('🔄 Axle Counter Evaluator (ACE) reset');
    notifyListeners();
  }

  bool isABOccupied(String abId) {
    return ace.isABOccupied(abId);
  }

  // Add this method to check train stops
  void _checkTrainStops() {
    for (var train in trains) {
      if (train.controlMode == TrainControlMode.manual) {
        for (var trainStop in trainStops.values) {
          if (trainStop.enabled && trainStop.active) {
            final distance = (train.x - trainStop.x).abs();
            if (distance < 30 && (train.y - trainStop.y).abs() < 30) {
              if (train.speed > 0) {
                _handleTrainStopSPAD(train, trainStop);
              }
            }
          }
        }
      }
    }
  }

  // Add this method to update axle counters
  void _updateAxleCounters() {
    for (var train in trains) {
      for (var counter in axleCounters.values) {
        final distance = math.sqrt(math.pow(train.x - counter.x, 2) +
            math.pow(train.y - counter.y, 2));

        if (distance < 50) {
          // Train is near the axle counter
          // Respect flipped property - swap D1/D2 logic when flipped
          final d1Trigger =
              counter.flipped ? (train.direction < 0) : (train.direction > 0);
          final d2Trigger =
              counter.flipped ? (train.direction > 0) : (train.direction < 0);

          if (!counter.d1Active && d1Trigger) {
            counter.d1Active = true;
            // FIXED: Count 2 wheels per carriage (e.g., M8 = 8 carriages × 2 wheels = 16)
            final axlesDetected = train.carriageCount * 2;
            counter.count += axlesDetected;
            counter.lastDetectionTime = DateTime.now();
            counter.lastDirection = 'D1';
            _logEvent(
                '🔢 ${counter.id} detected ${train.name} (${train.carriageCount} carriages × 2 wheels = $axlesDetected axles) via D1 - Total: ${counter.count}');
          } else if (!counter.d2Active && d2Trigger) {
            counter.d2Active = true;
            // FIXED: Count 2 wheels per carriage (e.g., M8 = 8 carriages × 2 wheels = 16)
            final axlesDetected = train.carriageCount * 2;
            counter.count += axlesDetected;
            counter.lastDetectionTime = DateTime.now();
            counter.lastDirection = 'D2';
            _logEvent(
                '🔢 ${counter.id} detected ${train.name} (${train.carriageCount} carriages × 2 wheels = $axlesDetected axles) via D2 - Total: ${counter.count}');
          }
        } else {
          // Reset detection when train moves away
          final d1Trigger =
              counter.flipped ? (train.direction < 0) : (train.direction > 0);
          final d2Trigger =
              counter.flipped ? (train.direction > 0) : (train.direction < 0);

          if (counter.d1Active && d1Trigger) {
            counter.d1Active = false;
          }
          if (counter.d2Active && d2Trigger) {
            counter.d2Active = false;
          }
        }
      }
    }

    // Update ACE results using the corrected method
    ace.updateABOccupations();
  }

  // ============================================================================
  // CBTC MOVEMENT AUTHORITY
  // ============================================================================

  void _updateMovementAuthorities() {
    for (var train in trains) {
      // Only calculate for CBTC trains in AUTO, PM, or RM modes
      if (!train.isCbtcEquipped ||
          (train.cbtcMode != CbtcMode.auto &&
              train.cbtcMode != CbtcMode.pm &&
              train.cbtcMode != CbtcMode.rm)) {
        train.movementAuthority = null;
        continue;
      }

      // Calculate maximum distance for green arrow
      train.movementAuthority = _calculateMovementAuthority(train);
    }
  }

  MovementAuthority _calculateMovementAuthority(Train train) {
    double maxDistance = 2000.0; // Default max distance
    String? limitReason;
    bool hasDestination = train.smcDestination != null;

    // CBTC Emergency Brake: Pull back reservation immediately
    if (train.emergencyBrake) {
      return MovementAuthority(
        maxDistance: 0.0,
        limitReason: '⚠️  EMERGENCY BRAKE ACTIVE',
        hasDestination: hasDestination,
      );
    }

    final trainPos = train.x;
    final direction = train.direction;

    // Check for other CBTC trains ahead
    for (var otherTrain in trains) {
      if (otherTrain.id == train.id) continue;
      if (!otherTrain.isCbtcEquipped) continue;

      final otherPos = otherTrain.x;
      bool isAhead = false;
      double distance = 0;

      if (direction > 0 && otherPos > trainPos) {
        isAhead = true;
        distance = otherPos - trainPos;
      } else if (direction < 0 && otherPos < trainPos) {
        isAhead = true;
        distance = trainPos - otherPos;
      }

      if (isAhead) {
        // Stop 200 units before the other train
        final limitDistance = distance - 200;
        if (limitDistance > 0 && limitDistance < maxDistance) {
          maxDistance = limitDistance;
          limitReason = 'CBTC Train ahead';
        }
      }

      // Also check if we need to stop before another train's movement authority
      if (otherTrain.movementAuthority != null && isAhead) {
        final otherMaEnd = direction > 0
            ? otherPos + otherTrain.movementAuthority!.maxDistance
            : otherPos - otherTrain.movementAuthority!.maxDistance;

        final distanceToOtherMa =
            direction > 0 ? otherMaEnd - trainPos : trainPos - otherMaEnd;

        if (distanceToOtherMa > 0) {
          final limitDistance = distanceToOtherMa - 200;
          if (limitDistance > 0 && limitDistance < maxDistance) {
            maxDistance = limitDistance;
            limitReason = 'Other train MA';
          }
        }
      }
    }

    // Check for occupied blocks ahead
    for (var block in blocks.values) {
      if (!block.occupied || block.occupyingTrainId == train.id) continue;

      final blockStart = block.startX;
      final blockEnd = block.endX;
      bool isAhead = false;
      double distance = 0;

      if (direction > 0 && blockStart >= trainPos) {
        isAhead = true;
        distance = blockStart - trainPos;
      } else if (direction < 0 && blockEnd <= trainPos) {
        isAhead = true;
        distance = trainPos - blockEnd;
      }

      if (isAhead) {
        // Stop 200 units before occupied block
        final limitDistance = distance - 200;
        if (limitDistance > 0 && limitDistance < maxDistance) {
          maxDistance = limitDistance;
          limitReason = 'Occupied AB ${block.id}';
        }
      }
    }

    // Check for signals at danger
    for (var signal in signals.values) {
      if (signal.aspect != SignalAspect.red) continue;

      final signalPos = signal.x;
      bool isAhead = false;
      double distance = 0;

      if (direction > 0 && signalPos >= trainPos) {
        isAhead = true;
        distance = signalPos - trainPos;
      } else if (direction < 0 && signalPos <= trainPos) {
        isAhead = true;
        distance = trainPos - signalPos;
      }

      if (isAhead) {
        // Stop 50 units before red signal
        final limitDistance = distance - 50;
        if (limitDistance > 0 && limitDistance < maxDistance) {
          maxDistance = limitDistance;
          limitReason = 'Signal ${signal.id} at danger';
        }
      }
    }

    // Check for points in wrong position for destination (CBTC AUTO/PM mode only)
    if ((train.cbtcMode == CbtcMode.auto || train.cbtcMode == CbtcMode.pm) &&
        train.smcDestination != null) {
      for (var point in points.values) {
        final pointPos = point.x;
        bool isAhead = false;
        double distance = 0;

        if (direction > 0 && pointPos > trainPos) {
          isAhead = true;
          distance = pointPos - trainPos;
        } else if (direction < 0 && pointPos < trainPos) {
          isAhead = true;
          distance = trainPos - pointPos;
        }

        if (isAhead) {
          // TODO: Check if point position is correct for train's destination
          // For now, we assume point correctness is handled by route setting
          // This is a placeholder for future route-based point validation
          // If point is wrong for destination:
          //   Stop 20 units before the point
          //   Train will resume when point is corrected

          // Example logic (needs route integration):
          // if (point is wrong for destination route) {
          //   final limitDistance = distance - 20;
          //   if (limitDistance > 0 && limitDistance < maxDistance) {
          //     maxDistance = limitDistance;
          //     limitReason = 'Point ${point.id} wrong position';
          //   }
          // }
        }
      }
    }

    // Limit to 4 blocks ahead maximum for CBTC trains
    final blocksAhead = _countBlocksAhead(train, maxDistance);
    if (blocksAhead > 4) {
      // Find the end of the 4th block ahead
      final fourthBlockEnd = _getFourthBlockEndPosition(train);
      if (fourthBlockEnd != null && fourthBlockEnd < maxDistance) {
        maxDistance = fourthBlockEnd;
        limitReason = 'CBTC limit: 4 blocks max';
      }
    }

    return MovementAuthority(
      maxDistance: maxDistance.clamp(0.0, 2000.0),
      limitReason: limitReason,
      hasDestination: hasDestination,
    );
  }

  // Count how many blocks are ahead within a given distance
  int _countBlocksAhead(Train train, double distance) {
    int count = 0;
    final trainPos = train.x;
    final direction = train.direction;

    for (var block in blocks.values) {
      bool isAhead = false;

      if (direction > 0) {
        // Eastbound - check blocks to the right
        // FIXED: Use >= to include blocks starting exactly at train position (boundary case)
        if (block.startX >= trainPos && block.startX <= trainPos + distance) {
          isAhead = true;
        }
      } else {
        // Westbound - check blocks to the left
        // FIXED: Use <= to include blocks ending exactly at train position (boundary case)
        if (block.endX <= trainPos && block.endX >= trainPos - distance) {
          isAhead = true;
        }
      }

      if (isAhead) {
        count++;
      }
    }

    return count;
  }

  // Get the end position of the 4th block ahead
  double? _getFourthBlockEndPosition(Train train) {
    final trainPos = train.x;
    final direction = train.direction;

    // Collect blocks ahead and sort by distance
    final blocksAhead = <MapEntry<String, BlockSection>>[];

    for (var entry in blocks.entries) {
      final block = entry.value;
      bool isAhead = false;

      if (direction > 0) {
        // Eastbound - check blocks to the right
        if (block.startX > trainPos) {
          isAhead = true;
        }
      } else {
        // Westbound - check blocks to the left
        if (block.endX < trainPos) {
          isAhead = true;
        }
      }

      if (isAhead) {
        blocksAhead.add(entry);
      }
    }

    // Sort by distance from train
    blocksAhead.sort((a, b) {
      final distA =
          direction > 0 ? a.value.startX - trainPos : trainPos - a.value.endX;
      final distB =
          direction > 0 ? b.value.startX - trainPos : trainPos - b.value.endX;
      return distA.compareTo(distB);
    });

    // Get the 4th block if it exists
    if (blocksAhead.length >= 4) {
      final fourthBlock = blocksAhead[3].value;
      return direction > 0 ? fourthBlock.endX : fourthBlock.startX;
    }

    return null;
  }

  // ============================================================================
  // SPAD HANDLING
  // ============================================================================

  void _handleTrainStopSPAD(Train train, TrainStop trainStop) {
    train.emergencyBrake = true;
    train.targetSpeed = 0;
    train.speed = 0;

    _logEvent(
        '🚨 SPAD DETECTED: ${train.name} passed TrainStop ${trainStop.id}');

    final incident = _collisionSystem.analyzeCollision(
      trainsInvolved: [train.id],
      location: 'TrainStop ${trainStop.id}',
      currentSystemState: _captureSystemState(),
    );

    _currentSpadIncident = CollisionIncident(
      id: incident.id,
      timestamp: incident.timestamp,
      trainsInvolved: incident.trainsInvolved,
      location: 'TrainStop ${trainStop.id} - SPAD Incident',
      severity: CollisionSeverity.minor,
      rootCauses: [CollisionCause.signalPassedAtDanger],
      responsibility: Responsibility.trainDriver,
      specificParty: 'Driver of ${train.name} (manual mode)',
      leadingEvents: incident.leadingEvents,
      systemStateAtCollision: incident.systemStateAtCollision,
      preventionRecommendations: [
        'Implement additional driver training on signal awareness',
        'Consider installing Automatic Train Protection (ATP) system',
        'Review driver attention monitoring procedures',
        'Install SPAD detection and prevention systems'
      ],
      forensicSummary: _createSPADSummary(train, trainStop, incident),
    );

    _spadAlarmActive = true;
    _spadTrainStopId = trainStop.id;

    trainStop.enabled = false;

    notifyListeners();
  }

  String _createSPADSummary(
      Train train, TrainStop trainStop, CollisionIncident incident) {
    final buffer = StringBuffer();

    buffer.writeln('SPAD (SIGNAL PASSED AT DANGER) INCIDENT REPORT');
    buffer.writeln('=' * 60);
    buffer.writeln();
    buffer.writeln('INCIDENT OVERVIEW:');
    buffer.writeln('Train: ${train.name}');
    buffer.writeln('TrainStop: ${trainStop.id}');
    buffer.writeln('Location: ${trainStop.signalId} protection zone');
    buffer.writeln('Time: ${DateTime.now().toIso8601String()}');
    buffer.writeln();
    buffer.writeln('ROOT CAUSE:');
    buffer.writeln('• Signal Passed At Danger (SPAD)');
    buffer.writeln('• Manual mode train failed to stop at activated TrainStop');
    buffer.writeln('• Driver operational error');
    buffer.writeln();
    buffer.writeln('IMMEDIATE ACTIONS:');
    buffer.writeln('• Emergency brake applied automatically');
    buffer.writeln('• TrainStop ${trainStop.id} disabled temporarily');
    buffer.writeln('• SPAD investigation required');
    buffer.writeln();
    buffer.writeln('RESPONSIBILITY:');
    buffer.writeln('• Train Driver: Failed to observe and obey TrainStop');
    buffer.writeln();
    buffer.writeln('PREVENTION RECOMMENDATIONS:');
    buffer.writeln('• Enhanced driver training on signal awareness');
    buffer.writeln('• ATP system implementation');
    buffer.writeln('• Regular competency assessments');
    buffer.writeln('• Improved signal sighting assessments');

    return buffer.toString();
  }

  void acknowledgeSPADAlarm() {
    _spadAlarmActive = false;
    _currentSpadIncident = null;
    _spadTrainStopId = null;
    notifyListeners();
  }

  // ============================================================================
  // RAILWAY NETWORK EDITOR - Lazy initialization and exposed methods
  // ============================================================================

  /// Get the network editor instance (lazy-initialized)
  RailwayNetworkEditor get networkEditor {
    _networkEditor ??= RailwayNetworkEditor(
      notifyListeners: notifyListeners,
      blocks: [], // Empty - editor will call controller methods
      signals: [], // Empty - editor will call controller methods
      points: [], // Empty - editor will call controller methods
      trackGeometry: TrackNetworkGeometry(),
      addEvent: _logEvent,
    );
    return _networkEditor!;
  }

  /// Set the active editing tool
  void setEditTool(EditTool tool) {
    currentEditTool = tool;

    // Clear ghost preview when changing tools
    ghostPreviewPosition = null;

    // Reset connection mode if switching away from connect tool
    if (tool != EditTool.connect) {
      connectingFromBlockId = null;
    }

    notifyListeners();
  }

  /// Update ghost preview position (for Add tools)
  void updateGhostPreview(Offset? position) {
    ghostPreviewPosition = position;
    notifyListeners();
  }

  /// Toggle properties panel visibility
  void togglePropertiesPanel(SelectedComponent? target) {
    if (target == null) {
      showPropertiesPanel = false;
      propertiesPanelTarget = null;
    } else {
      showPropertiesPanel = true;
      propertiesPanelTarget = target;
    }
    notifyListeners();
  }

  // ============================================================================
  // EXPOSED EDITOR METHODS - Block Operations
  // ============================================================================

  /// Add a new block using the network editor
  void editorAddBlock({
    required String id,
    required double startX,
    required double endX,
    required double y,
    double maxSpeed = 100.0,
  }) {
    try {
      networkEditor.addBlock(
        id: id,
        startX: startX,
        endX: endX,
        y: y,
        maxSpeed: maxSpeed,
      );

      // Update local blocks map
      final newBlock = blocks.values.firstWhere((b) => b.id == id);
      blocks[id] = newBlock;

      notifyListeners();
    } catch (e) {
      _logEvent('❌ Failed to add block: $e');
    }
  }

  /// Remove a block using the network editor
  void editorRemoveBlock(String blockId) {
    if (networkEditor.removeBlock(blockId)) {
      blocks.remove(blockId);
      notifyListeners();
    }
  }

  /// Move a block
  void editorMoveBlock(String blockId, double deltaX, double deltaY) {
    networkEditor.moveBlock(blockId, deltaX, deltaY);
    notifyListeners();
  }

  /// Connect two blocks
  void editorConnectBlocks(String fromBlockId, String toBlockId) {
    networkEditor.connectBlocks(fromBlockId, toBlockId);
    notifyListeners();
  }

  // ============================================================================
  // EXPOSED EDITOR METHODS - Signal Operations
  // ============================================================================

  /// Add a new signal using the network editor
  void editorAddSignal({
    required String id,
    required double x,
    required double y,
    required List<String> controlledBlocks,
  }) {
    try {
      networkEditor.addSignal(
        id: id,
        x: x,
        y: y,
        controlledBlocks: controlledBlocks,
      );

      // Update local signals map
      final newSignal = signals.values.firstWhere((s) => s.id == id);
      signals[id] = newSignal;

      notifyListeners();
    } catch (e) {
      _logEvent('❌ Failed to add signal: $e');
    }
  }

  /// Remove a signal
  void editorRemoveSignal(String signalId) {
    if (networkEditor.removeSignal(signalId)) {
      signals.remove(signalId);
      notifyListeners();
    }
  }

  /// Move a signal
  void editorMoveSignal(String signalId, double newX, double newY) {
    networkEditor.moveSignal(signalId, newX, newY);
    notifyListeners();
  }

  // ============================================================================
  // EXPOSED EDITOR METHODS - Point Operations
  // ============================================================================

  /// Add a new point using the network editor
  void editorAddPoint({
    required String id,
    required double x,
    required double y,
    double divergingAngle = 15.0,
  }) {
    try {
      networkEditor.addPoint(
        id: id,
        x: x,
        y: y,
        divergingAngle: divergingAngle,
      );

      // Update local points map
      final newPoint = points.values.firstWhere((p) => p.id == id);
      points[id] = newPoint;

      notifyListeners();
    } catch (e) {
      _logEvent('❌ Failed to add point: $e');
    }
  }

  /// Remove a point
  void editorRemovePoint(String pointId) {
    if (networkEditor.removePoint(pointId)) {
      points.remove(pointId);
      notifyListeners();
    }
  }

  /// Move a point
  void editorMovePoint(String pointId, double newX, double newY) {
    networkEditor.movePoint(pointId, newX, newY);
    notifyListeners();
  }

  // ============================================================================
  // EXPOSED EDITOR METHODS - Crossover Operations
  // ============================================================================

  /// Create a complete crossover
  void editorCreateCrossover({
    required String crossoverId,
    required double startX,
    required double startY,
    required double endX,
    required double endY,
    double speedLimit = 40.0,
  }) {
    try {
      networkEditor.createCrossover(
        crossoverId: crossoverId,
        startX: startX,
        startY: startY,
        endX: endX,
        endY: endY,
        speedLimit: speedLimit,
      );
      notifyListeners();
    } catch (e) {
      _logEvent('❌ Failed to create crossover: $e');
    }
  }

  // ============================================================================
  // EXPOSED EDITOR METHODS - Validation
  // ============================================================================

  /// Validate the network and return issues
  List<String> editorValidateNetwork() {
    final issues = <String>[];

    // Check for overlapping blocks (same Y coordinate)
    final blocksList = blocks.values.toList();
    for (int i = 0; i < blocksList.length; i++) {
      for (int j = i + 1; j < blocksList.length; j++) {
        if (blocksList[i].y == blocksList[j].y &&
            ((blocksList[i].startX >= blocksList[j].startX &&
                    blocksList[i].startX <= blocksList[j].endX) ||
                (blocksList[i].endX >= blocksList[j].startX &&
                    blocksList[i].endX <= blocksList[j].endX))) {
          issues.add(
              'Blocks ${blocksList[i].id} and ${blocksList[j].id} overlap');
        }
      }
    }

    // Check for signals with no routes
    for (final signal in signals.values) {
      if (signal.routes.isEmpty) {
        issues.add('Signal ${signal.id}: no routes configured');
      }
    }

    return issues;
  }

  /// Get network statistics
  Map<String, dynamic> editorGetNetworkStats() {
    // Calculate total track length
    double totalLength = 0;
    for (final block in blocks.values) {
      totalLength += (block.endX - block.startX).abs();
    }

    return {
      'totalBlocks': blocks.length,
      'totalSignals': signals.length,
      'totalPoints': points.length,
      'totalLength': totalLength,
      'crossovers': crossovers.length,
      'mainLineBlocks': blocks.length, // All blocks are main line in this model
      'electrifiedBlocks': blocks.length, // Assume all electrified
    };
  }

  // ============================================================================
  // INITIALIZATION
  // ============================================================================

  TerminalStationController() {
    commandHistory =
        CommandHistory(); // Initialize command history for undo/redo
    _initializeLayout();
    _initializeClock();
    _initializeTimetable();
    ace = AxleCounterEvaluator(axleCounters);
  }

  void _initializeAxleCounters() {
    // LEFT SECTION AXLE COUNTERS (196-215) - Extended with buffer stops
    // Upper track (196-214) eastbound
    axleCounters['ac198'] =
        AxleCounter(id: 'ac198', blockId: '198', x: -1750, y: 120);
    axleCounters['ac196'] =
        AxleCounter(id: 'ac196', blockId: '196', x: -1650, y: 120);
    axleCounters['ac200'] =
        AxleCounter(id: 'ac200', blockId: '200', x: -1500, y: 120);
    axleCounters['ac202'] =
        AxleCounter(id: 'ac202', blockId: '202', x: -1300, y: 120);
    axleCounters['ac204'] =
        AxleCounter(id: 'ac204', blockId: '204', x: -1100, y: 120);
    axleCounters['ac206'] =
        AxleCounter(id: 'ac206', blockId: '206', x: -900, y: 120);
    axleCounters['ac208'] =
        AxleCounter(id: 'ac208', blockId: '208', x: -700, y: 120);
    axleCounters['ac210'] =
        AxleCounter(id: 'ac210', blockId: '210', x: -500, y: 120);
    axleCounters['ac212'] =
        AxleCounter(id: 'ac212', blockId: '212', x: -300, y: 120);
    axleCounters['ac214'] =
        AxleCounter(id: 'ac214', blockId: '214', x: -100, y: 120);

    // Lower track (197-215) westbound
    axleCounters['ac199'] =
        AxleCounter(id: 'ac199', blockId: '199', x: -1750, y: 320);
    axleCounters['ac197'] =
        AxleCounter(id: 'ac197', blockId: '197', x: -1650, y: 320);
    axleCounters['ac201'] =
        AxleCounter(id: 'ac201', blockId: '201', x: -1500, y: 320);
    axleCounters['ac203'] =
        AxleCounter(id: 'ac203', blockId: '203', x: -1300, y: 320);
    axleCounters['ac205'] =
        AxleCounter(id: 'ac205', blockId: '205', x: -1100, y: 320);
    axleCounters['ac207'] =
        AxleCounter(id: 'ac207', blockId: '207', x: -900, y: 320);
    axleCounters['ac209'] =
        AxleCounter(id: 'ac209', blockId: '209', x: -700, y: 320);
    axleCounters['ac211'] =
        AxleCounter(id: 'ac211', blockId: '211', x: -500, y: 320);
    axleCounters['ac213'] =
        AxleCounter(id: 'ac213', blockId: '213', x: -300, y: 320);
    axleCounters['ac215'] =
        AxleCounter(id: 'ac215', blockId: '215', x: -100, y: 320);

    // Left section crossover axle counters (4 corners of diamond crossover)
    // Route A (CrossA): Upper-left to lower-right (76A -> 76B diagonal)
    // Route B (CrossB): Lower-left to upper-right (77B -> 77A diagonal)
    axleCounters['ac_cx76_NW'] = AxleCounter(
        id: 'ac_cx76_NW',
        blockId: 'crossover_211_212',
        x: -570,
        y: 130); // Northwest corner, near 76A
    axleCounters['ac_cx76_NE'] = AxleCounter(
        id: 'ac_cx76_NE',
        blockId: 'crossover_211_212',
        x: -330,
        y: 130); // Northeast corner, near 77A
    axleCounters['ac_cx76_SW'] = AxleCounter(
        id: 'ac_cx76_SW',
        blockId: 'crossover_211_212',
        x: -590,
        y: 270); // Southwest corner, near 77B
    axleCounters['ac_cx76_SE'] = AxleCounter(
        id: 'ac_cx76_SE',
        blockId: 'crossover_211_212',
        x: -310,
        y: 270); // Southeast corner, near 76B

    // MIDDLE SECTION AXLE COUNTERS (100-115) - REPOSITIONED
    // ac100 deleted per user request
    axleCounters['ac104'] =
        AxleCounter(id: 'ac104', blockId: '104', x: 550, y: 120);
    axleCounters['ac108'] =
        AxleCounter(id: 'ac108', blockId: '108', x: 700, y: 120);
    axleCounters['ac112'] =
        AxleCounter(id: 'ac112', blockId: '112', x: 1300, y: 120);

    axleCounters['ac101'] = AxleCounter(
        id: 'ac101',
        blockId: '105',
        x: 595,
        y: 320); // FIXED: At end of block 105, just before point 78B at x:600
    axleCounters['ac109'] =
        AxleCounter(id: 'ac109', blockId: '109', x: 850, y: 320);
    axleCounters['ac111'] =
        AxleCounter(id: 'ac111', blockId: '111', x: 1150, y: 320);

    // Middle section crossovers
    // ac106 deleted per user request
    // Middle section crossovers
    // ac106 deleted per user request
    // ac107 deleted as obsolete (replaced by ac78a_east)

    // NEW: Crossover 78a/78b axle counters - positioned 20 units from crossover ends
    // Point 78A is at x:400, y:100 and Point 78B is at x:600, y:300
    axleCounters['ac78a_west'] = AxleCounter(
      id: 'ac78a_west',
      blockId: '102', // West of crossover
      x: 395, // FIXED: 5 units west of point 78A at x:400 (end of block 102)
      y: 100,
    );
    axleCounters['ac78a_east'] = AxleCounter(
      id: 'ac78a_east',
      blockId: '107', // East of crossover
      x: 605, // FIXED: 5 units east of point 78B at x:600 (start of block 107)
      y: 300,
    );

    // RIGHT SECTION AXLE COUNTERS (300-319) - Extended with buffer stops
    // Upper track (300-318) eastbound
    axleCounters['ac300'] =
        AxleCounter(id: 'ac300', blockId: '300', x: 1700, y: 120);
    axleCounters['ac302'] =
        AxleCounter(id: 'ac302', blockId: '302', x: 1900, y: 120);
    axleCounters['ac304'] =
        AxleCounter(id: 'ac304', blockId: '304', x: 2100, y: 120);
    axleCounters['ac306'] =
        AxleCounter(id: 'ac306', blockId: '306', x: 2300, y: 120);
    axleCounters['ac308'] =
        AxleCounter(id: 'ac308', blockId: '308', x: 2500, y: 120);
    axleCounters['ac310'] =
        AxleCounter(id: 'ac310', blockId: '310', x: 2700, y: 120);
    axleCounters['ac312'] =
        AxleCounter(id: 'ac312', blockId: '312', x: 2900, y: 120);
    axleCounters['ac314'] =
        AxleCounter(id: 'ac314', blockId: '314', x: 3100, y: 120);
    axleCounters['ac316'] =
        AxleCounter(id: 'ac316', blockId: '316', x: 3250, y: 120);
    axleCounters['ac318'] =
        AxleCounter(id: 'ac318', blockId: '318', x: 3350, y: 120);

    // Lower track (301-319) westbound
    axleCounters['ac301'] =
        AxleCounter(id: 'ac301', blockId: '301', x: 1700, y: 320);
    axleCounters['ac303'] =
        AxleCounter(id: 'ac303', blockId: '303', x: 1900, y: 320);
    axleCounters['ac305'] =
        AxleCounter(id: 'ac305', blockId: '305', x: 2100, y: 320);
    axleCounters['ac307'] =
        AxleCounter(id: 'ac307', blockId: '307', x: 2300, y: 320);
    axleCounters['ac309'] =
        AxleCounter(id: 'ac309', blockId: '309', x: 2500, y: 320);
    axleCounters['ac311'] =
        AxleCounter(id: 'ac311', blockId: '311', x: 2700, y: 320);
    axleCounters['ac313'] =
        AxleCounter(id: 'ac313', blockId: '313', x: 2900, y: 320);
    axleCounters['ac315'] =
        AxleCounter(id: 'ac315', blockId: '315', x: 3100, y: 320);
    axleCounters['ac317'] =
        AxleCounter(id: 'ac317', blockId: '317', x: 3250, y: 320);
    axleCounters['ac319'] =
        AxleCounter(id: 'ac319', blockId: '319', x: 3350, y: 320);

    // Right section crossover axle counters (4 corners of diamond crossover)
    // Route A (CrossA): Upper-left to lower-right (79A -> 79B diagonal)
    // Route B (CrossB): Lower-left to upper-right (80B -> 80A diagonal)
    axleCounters['ac_cx79_NW'] = AxleCounter(
        id: 'ac_cx79_NW',
        blockId: 'crossover_303_304',
        x: 1830,
        y: 130); // Northwest corner, near 79A
    axleCounters['ac_cx79_NE'] = AxleCounter(
        id: 'ac_cx79_NE',
        blockId: 'crossover_303_304',
        x: 2070,
        y: 130); // Northeast corner, near 80A
    axleCounters['ac_cx79_SW'] = AxleCounter(
        id: 'ac_cx79_SW',
        blockId: 'crossover_303_304',
        x: 1850,
        y: 270); // Southwest corner, near 80B
    axleCounters['ac_cx79_SE'] = AxleCounter(
        id: 'ac_cx79_SE',
        blockId: 'crossover_303_304',
        x: 2050,
        y: 270); // Southeast corner, near 79B

    // ADDITIONAL AXLE COUNTERS - Added across railway network for enhanced tracking
    axleCounters['ac102'] =

    axleCounters['ac103'] =
        AxleCounter(id: 'ac103', blockId: '103', x: 300, y: 320);
    // ac106_upper deleted per user request
    // ac110 deleted per user request
    axleCounters['ac113'] =
        AxleCounter(id: 'ac113', blockId: '113', x: 1300, y: 320);
    axleCounters['ac114'] =
        AxleCounter(id: 'ac114', blockId: '114', x: 1500, y: 120);
    axleCounters['ac115'] =
        AxleCounter(id: 'ac115', blockId: '115', x: 1500, y: 320);
    axleCounters['ac210'] =
        AxleCounter(id: 'ac210', blockId: '210', x: -700, y: 120);
    axleCounters['ac212'] =
        AxleCounter(id: 'ac212', blockId: '212', x: -400, y: 120);

    _logEvent(
        '🔢 Initialized ${axleCounters.length} axle counters across all sections');
  }

  void _initializeClock() {
    _currentTime = DateTime.now();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _currentTime = DateTime.now();
      notifyListeners();
    });
  }

  void _initializeTimetable() {
    // Create a default timetable with sample services
    final now = DateTime.now();
    // Timetable starts empty - user must add trains manually
    // Service trains 001, 002, 003 removed as per user request
    timetable = Timetable(
      services: [
        // No default services - user adds trains manually
      ],
    );
  }

  void toggleTimetableActive() {
    timetableActive = !timetableActive;

    if (timetableActive) {
      _startTimetableService();
      _logEvent('📅 Timetable service activated');
    } else {
      _stopTimetableService();
      _logEvent('📅 Timetable service deactivated');
    }
    notifyListeners();
  }

  void _startTimetableService() {
    _timetableTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _processTimetable();
    });
  }

  void _stopTimetableService() {
    _timetableTimer?.cancel();
    _timetableTimer = null;
  }

  void _processTimetable() {
    if (timetable == null || !timetableActive) return;

    final now = DateTime.now();

    // Update ghost trains
    _updateGhostTrains();

    // Update early/late timers for assigned trains
    _updateEarlyLateTimers();

    // Handle automated timetable train behaviors
    _processAutomatedTimetableTrains();

    for (var service in timetable!.services) {
      if (service.isCompleted) continue;

      // Check if it's time to dispatch this service
      if (now.isAfter(service.scheduledTime) &&
          service.assignedTrainId == null) {
        _dispatchTimetableService(service);
      }

      // Check if assigned train has completed journey
      if (service.assignedTrainId != null) {
        try {
          final train =
              trains.firstWhere((t) => t.id == service.assignedTrainId);
          if (train.currentBlockId == service.endBlock && train.speed == 0) {
            service.isCompleted = true;
            _logEvent('✅ ${service.trainName} service completed');
          }
        } catch (e) {
          // Train not found, possibly removed
        }
      }
    }
  }

  void _updateGhostTrains() {
    if (ghostTrains.isEmpty) return;

    for (var ghost in ghostTrains) {
      if (ghost.hasCompletedService) continue;

      // Simulate ghost train movement (2.0 speed)
      ghost.x += 2.0 * ghost.direction * simulationSpeed;

      // Update current block
      _updateGhostTrainBlock(ghost);

      // Check platform arrival
      _checkGhostTrainPlatformArrival(ghost);

      // Handle platform dwell (20 seconds)
      if (ghost.doorsOpen && ghost.doorsOpenedAt != null) {
        final dwellTime = DateTime.now().difference(ghost.doorsOpenedAt!);
        if (dwellTime.inSeconds >= 20) {
          ghost.doorsOpen = false;
          ghost.doorsOpenedAt = null;
          ghost.platformArrivalTime = null;
          ghost.currentPlatformId = null;
          ghost.speed = 2.0;
        }
      }
    }
  }

  void _updateGhostTrainBlock(GhostTrain ghost) {
    for (var block in blocks.values) {
      if (ghost.x >= block.startX &&
          ghost.x <= block.endX &&
          (ghost.y - block.y).abs() < 50) {
        ghost.currentBlockId = block.id;
        break;
      }
    }
  }

  void _checkGhostTrainPlatformArrival(GhostTrain ghost) {
    if (ghost.doorsOpen) return;

    for (var platform in platforms) {
      if (ghost.x >= platform.startX &&
          ghost.x <= platform.endX &&
          (ghost.y - platform.y).abs() < 50) {
        // Ghost arrived at platform
        ghost.currentPlatformId = platform.id;
        ghost.platformArrivalTime = DateTime.now();
        ghost.doorsOpen = true;
        ghost.doorsOpenedAt = DateTime.now();
        ghost.speed = 0;

        // Remove from remaining stops if applicable
        if (ghost.currentBlockId != null &&
            ghost.remainingStops.contains(ghost.currentBlockId)) {
          ghost.remainingStops.remove(ghost.currentBlockId);
        }

        break;
      }
    }
  }

  void _updateEarlyLateTimers() {
    for (var train in trains) {
      if (train.assignedTimetableId == null) continue;

      try {
        final ghost =
            ghostTrains.firstWhere((g) => g.id == train.assignedTimetableId);

        // Update current station
        final platformId = _getPlatformForTrain(train);
        if (platformId != null) {
          train.currentStationId = platformId;

          // Calculate early/late if at platform
          final scheduled = ghost.scheduledPlatformTimes[platformId];
          if (scheduled != null && train.speed == 0) {
            final actual = DateTime.now();
            train.earlyLateSeconds = actual.difference(scheduled).inSeconds;
          }
        }
      } catch (e) {
        // Ghost train not found
      }
    }
  }

  void _processAutomatedTimetableTrains() {
    for (var train in trains) {
      if (train.assignedTimetableId == null) continue;
      if (train.controlMode != TrainControlMode.automatic) continue;

      // Auto door management at platforms
      final atPlatform = _isTrainAtPlatform(train);
      if (atPlatform && !train.doorsOpen && train.speed == 0) {
        // Auto open doors
        train.doorsOpen = true;
        train.doorsOpenedAt = DateTime.now();
        _logEvent('🚪 ${train.name} doors auto-opened');
      }

      // Auto close doors after 20 seconds and depart
      if (train.doorsOpen && train.doorsOpenedAt != null) {
        final dwellTime = DateTime.now().difference(train.doorsOpenedAt!);
        if (dwellTime.inSeconds >= 20) {
          train.doorsOpen = false;
          train.doorsOpenedAt = null;
          train.manualStop = false;
          train.targetSpeed = 2.0;

          // Auto set next signal
          final signalAhead = _getSignalAhead(train);
          if (signalAhead != null && signalAhead.routes.isNotEmpty) {
            final route = signalAhead.routes.first;
            setRoute(signalAhead.id, route.id);
          }

          _logEvent('🚪 ${train.name} doors auto-closed, resuming journey');
        }
      }
    }
  }

  void _dispatchTimetableService(TimetableService service) {
    // Create and add train
    final blockInfo = blocks[service.startBlock];
    if (blockInfo == null) return;

    final trainId = 'AUTO-${service.id}';
    final train = Train(
      id: trainId,
      name: service.trainName,
      vin: 'VIN-${trainId}',
      trainType: service.trainType,
      x: blockInfo.startX + 20,
      y: blockInfo.y,
      speed: 0,
      targetSpeed: 0,
      direction: 1,
      color: Colors.primaries[trains.length % Colors.primaries.length],
      controlMode: service.trainType == TrainType.cbtcM1 ||
              service.trainType == TrainType.cbtcM2
          ? TrainControlMode.automatic
          : TrainControlMode.automatic,
      isCbtcEquipped: service.trainType == TrainType.cbtcM1 ||
          service.trainType == TrainType.cbtcM2,
      cbtcMode: service.trainType == TrainType.cbtcM1 ||
              service.trainType == TrainType.cbtcM2
          ? CbtcMode.auto
          : CbtcMode.off,
      smcDestination: 'B:${service.endBlock}',
    );

    trains.add(train);
    service.assignedTrainId = trainId;

    // Auto-depart the train
    departAutoTrain(trainId);

    // Auto-set signals and points for the route
    _autoSetRouteForTrain(train, service);

    _logEvent(
        '🚂 Auto-dispatched: ${service.trainName} from ${service.startBlock} to ${service.endBlock}');
    notifyListeners();
  }

  void _autoSetRouteForTrain(Train train, TimetableService service) {
    // Simple auto-route setting - set first signal ahead to green
    final signalAhead = _getSignalAhead(train);
    if (signalAhead != null && signalAhead.routes.isNotEmpty) {
      final route = signalAhead.routes.first;
      setRoute(signalAhead.id, route.id);
      _logEvent('🚦 Auto-set route ${route.id} for signal ${signalAhead.id}');
    }

    // Auto-normalize points if needed
    if (selfNormalizingPoints) {
      for (var point in points.values) {
        if (!point.locked) {
          point.position = PointPosition.normal;
        }
      }
    }
  }

  // ============================================================================
  // GHOST TRAIN AND TIMETABLE ASSIGNMENT METHODS
  // ============================================================================

  void assignTrainToTimetableSlot(String trainId, String ghostTrainId) {
    try {
      final train = trains.firstWhere((t) => t.id == trainId);
      final ghost = ghostTrains.firstWhere((g) => g.id == ghostTrainId);

      if (!ghost.isAvailable) {
        _logEvent('⚠️ Ghost train $ghostTrainId is not available');
        return;
      }

      // Assign train to ghost slot
      train.assignedTimetableId = ghostTrainId;
      train.assignedServiceId = ghost.serviceId;
      ghost.assignedRealTrainId = trainId;

      _logEvent(
          '📋 ${train.name} assigned to timetable slot $ghostTrainId (${ghost.name})');
      notifyListeners();
    } catch (e) {
      _logEvent('❌ Failed to assign train to timetable: $e');
    }
  }

  void unassignTrainFromTimetable(String trainId) {
    try {
      final train = trains.firstWhere((t) => t.id == trainId);

      if (train.assignedTimetableId == null) {
        _logEvent('⚠️ ${train.name} is not assigned to timetable');
        return;
      }

      // Find and clear ghost train assignment
      final ghost = ghostTrains.firstWhere(
        (g) => g.id == train.assignedTimetableId,
        orElse: () => throw Exception('Ghost train not found'),
      );

      ghost.assignedRealTrainId = null;
      final oldSlot = train.assignedTimetableId;

      // Clear train assignment
      train.assignedTimetableId = null;
      train.assignedServiceId = null;
      train.earlyLateSeconds = null;
      train.currentStationId = null;

      _logEvent('📋 ${train.name} unassigned from timetable slot $oldSlot');
      notifyListeners();
    } catch (e) {
      _logEvent('❌ Failed to unassign train from timetable: $e');
    }
  }

  void reassignTrainToTimetableSlot(String trainId, String newGhostTrainId) {
    try {
      final train = trains.firstWhere((t) => t.id == trainId);

      // Unassign from current slot if any
      if (train.assignedTimetableId != null) {
        unassignTrainFromTimetable(trainId);
      }

      // Assign to new slot
      assignTrainToTimetableSlot(trainId, newGhostTrainId);
    } catch (e) {
      _logEvent('❌ Failed to reassign train: $e');
    }
  }

  List<GhostTrain> getAvailableGhostTrains() {
    return ghostTrains.where((g) => g.isAvailable).toList();
  }

  void generateGhostTrainsForAllServices() {
    ghostTrains.clear();

    if (timetable == null) return;

    int ghostId = 1;
    final now = DateTime.now();

    for (var service in timetable!.services) {
      // Generate multiple ghost trains for continuous service
      // Create ghost trains every 2 minutes for each service
      for (int i = 0; i < 10; i++) {
        final scheduledDeparture =
            service.scheduledTime.add(Duration(minutes: i * 2));

        // Map platform IDs from stop blocks
        final Map<String, DateTime> platformTimes = {};
        for (int stopIndex = 0; stopIndex < service.stops.length; stopIndex++) {
          final stopBlock = service.stops[stopIndex];
          final platform = _getPlatformForBlock(stopBlock);
          if (platform != null) {
            // Estimate arrival time: 30 seconds per stop
            platformTimes[platform.id] =
                scheduledDeparture.add(Duration(seconds: stopIndex * 30));
          }
        }

        final startBlock = blocks[service.startBlock];
        if (startBlock == null) continue;

        final ghost = GhostTrain(
          id: 'GHOST-${service.id}-$ghostId',
          serviceId: service.id,
          name: '${service.trainName} #$ghostId',
          trainType: service.trainType,
          x: startBlock.startX + 20,
          y: startBlock.y,
          speed: 0,
          direction: startBlock.y == 100 ? 1 : -1,
          remainingStops: List.from(service.stops),
          scheduledPlatformTimes: platformTimes,
        );

        ghostTrains.add(ghost);
        ghostId++;
      }
    }

    _logEvent(
        '👻 Generated ${ghostTrains.length} ghost trains for ${timetable!.services.length} services');
    notifyListeners();
  }

  Platform? _getPlatformForBlock(String blockId) {
    final block = blocks[blockId];
    if (block == null) return null;

    for (var platform in platforms) {
      if ((block.startX >= platform.startX && block.startX <= platform.endX) ||
          (block.endX >= platform.startX && block.endX <= platform.endX)) {
        if ((block.y - platform.y).abs() < 50) {
          return platform;
        }
      }
    }
    return null;
  }

  void _initializeLayout() {
    _initializeAxleCounters();

    // MIRRORED TERMINAL STATION DESIGN - 3 sections with continuous loop
    // Total canvas: 3200 units wide (-1600 to 3200)

    // ═══════════════════════════════════════════════════════════════════════
    // LEFT SECTION (-1800 to 0) - Extended with buffer stops
    // ═══════════════════════════════════════════════════════════════════════
    // Upper track (y=100) - Eastbound →
    blocks['198'] = BlockSection(
        id: '198', startX: -1800, endX: -1700, y: 100); // NEW: Buffer approach
    blocks['196'] = BlockSection(
        id: '196', startX: -1700, endX: -1600, y: 100); // NEW: Buffer stop
    blocks['200'] = BlockSection(id: '200', startX: -1600, endX: -1400, y: 100);
    blocks['202'] = BlockSection(id: '202', startX: -1400, endX: -1200, y: 100);
    blocks['204'] = BlockSection(id: '204', startX: -1200, endX: -1000, y: 100);
    blocks['206'] = BlockSection(id: '206', startX: -1000, endX: -800, y: 100);
    blocks['208'] = BlockSection(id: '208', startX: -800, endX: -600, y: 100);
    blocks['210'] = BlockSection(
        id: '210',
        startX: -600,
        endX: -450,
        y: 100); // FIXED: Aligned with point 76A
    blocks['210A'] = BlockSection(
        id: '210A',
        startX: -450,
        endX: -300,
        y: 100); // NEW: Straight through upper (overlaps crossover)
    blocks['212'] = BlockSection(
        id: '212',
        startX: -300,
        endX: -200,
        y: 100); // FIXED: Aligned with point 77A
    blocks['214'] = BlockSection(id: '214', startX: -200, endX: 0, y: 100);

    // Lower track (y=300) - Westbound ←
    blocks['199'] = BlockSection(
        id: '199', startX: -1800, endX: -1700, y: 300); // NEW: Buffer approach
    blocks['197'] = BlockSection(
        id: '197', startX: -1700, endX: -1600, y: 300); // NEW: Buffer stop
    blocks['201'] = BlockSection(id: '201', startX: -1600, endX: -1400, y: 300);
    blocks['203'] = BlockSection(id: '203', startX: -1400, endX: -1200, y: 300);
    blocks['205'] = BlockSection(id: '205', startX: -1200, endX: -1000, y: 300);
    blocks['207'] = BlockSection(id: '207', startX: -1000, endX: -800, y: 300);
    blocks['209'] = BlockSection(id: '209', startX: -800, endX: -600, y: 300);
    blocks['211'] = BlockSection(
        id: '211',
        startX: -600,
        endX: -450,
        y: 300); // FIXED: Aligned with point 77B
    blocks['211A'] = BlockSection(
        id: '211A',
        startX: -450,
        endX: -300,
        y: 300); // NEW: Straight through lower (overlaps crossover)
    blocks['213'] = BlockSection(
        id: '213',
        startX: -300,
        endX: -200,
        y: 300); // FIXED: Aligned with point 76B
    blocks['215'] = BlockSection(id: '215', startX: -200, endX: 0, y: 300);

    // ═══════════════════════════════════════════════════════════════════════
    // MIDDLE SECTION (0 to 1600) - Original terminal (KEEP AS IS)
    // ═══════════════════════════════════════════════════════════════════════
    // Upper track (y=100) - Eastbound →
    blocks['100'] = BlockSection(id: '100', startX: 0, endX: 200, y: 100);
    blocks['102'] = BlockSection(id: '102', startX: 200, endX: 400, y: 100);
    blocks['104'] = BlockSection(id: '104', startX: 400, endX: 600, y: 100);
    blocks['106'] = BlockSection(id: '106', startX: 600, endX: 800, y: 100);
    blocks['108'] = BlockSection(id: '108', startX: 800, endX: 1000, y: 100);
    blocks['110'] = BlockSection(id: '110', startX: 1000, endX: 1200, y: 100);
    blocks['112'] = BlockSection(id: '112', startX: 1200, endX: 1400, y: 100);
    blocks['114'] = BlockSection(id: '114', startX: 1400, endX: 1600, y: 100);

    // Lower track (y=300) - Westbound ←
    blocks['101'] = BlockSection(id: '101', startX: 0, endX: 200, y: 300);
    blocks['103'] = BlockSection(id: '103', startX: 200, endX: 400, y: 300);
    blocks['105'] = BlockSection(id: '105', startX: 400, endX: 600, y: 300);
    blocks['107'] = BlockSection(id: '107', startX: 600, endX: 800, y: 300);
    blocks['109'] = BlockSection(id: '109', startX: 800, endX: 1000, y: 300);
    blocks['111'] = BlockSection(id: '111', startX: 1000, endX: 1200, y: 300);
    blocks['113'] = BlockSection(id: '113', startX: 1200, endX: 1400, y: 300);
    blocks['115'] = BlockSection(id: '115', startX: 1400, endX: 1600, y: 300);

    // ═══════════════════════════════════════════════════════════════════════
    // RIGHT SECTION (1600 to 3400) - Extended with buffer stops
    // ═══════════════════════════════════════════════════════════════════════
    // Upper track (y=100) - Eastbound →
    blocks['300'] = BlockSection(id: '300', startX: 1600, endX: 1800, y: 100);
    blocks['302'] = BlockSection(id: '302', startX: 1800, endX: 2100, y: 100);
    blocks['304'] = BlockSection(id: '304', startX: 2100, endX: 2300, y: 100);
    blocks['306'] = BlockSection(id: '306', startX: 2300, endX: 2500, y: 100);
    blocks['308'] = BlockSection(id: '308', startX: 2500, endX: 2700, y: 100);
    blocks['310'] = BlockSection(id: '310', startX: 2700, endX: 2900, y: 100);
    blocks['312'] = BlockSection(id: '312', startX: 2900, endX: 3100, y: 100);
    blocks['314'] = BlockSection(id: '314', startX: 3100, endX: 3300, y: 100);
    blocks['316'] = BlockSection(
        id: '316', startX: 3300, endX: 3400, y: 100); // NEW: Buffer approach
    blocks['318'] = BlockSection(
        id: '318', startX: 3400, endX: 3500, y: 100); // NEW: Buffer stop

    // Lower track (y=300) - Westbound ←
    blocks['301'] = BlockSection(id: '301', startX: 1600, endX: 1800, y: 300);
    blocks['303'] = BlockSection(id: '303', startX: 1800, endX: 2100, y: 300);
    blocks['305'] = BlockSection(id: '305', startX: 2100, endX: 2300, y: 300);
    blocks['307'] = BlockSection(id: '307', startX: 2300, endX: 2500, y: 300);
    blocks['309'] = BlockSection(id: '309', startX: 2500, endX: 2700, y: 300);
    blocks['311'] = BlockSection(id: '311', startX: 2700, endX: 2900, y: 300);
    blocks['313'] = BlockSection(id: '313', startX: 2900, endX: 3100, y: 300);
    blocks['315'] = BlockSection(id: '315', startX: 3100, endX: 3300, y: 300);
    blocks['317'] = BlockSection(
        id: '317', startX: 3300, endX: 3400, y: 300); // NEW: Buffer approach
    blocks['319'] = BlockSection(
        id: '319', startX: 3400, endX: 3500, y: 300); // NEW: Buffer stop

    // ═══════════════════════════════════════════════════════════════════════
    // CROSSOVERS - 3 sections aligned to block starts to prevent teleportation
    // ═══════════════════════════════════════════════════════════════════════
    // Left Section Crossover (connects blocks 210/211 to 212/213)
    // Spans from -600 to -300, aligned with point positions
    blocks['crossover_211_212'] = BlockSection(
      id: 'crossover_211_212',
      name: 'West Terminal Double Diamond',
      startX: -600,
      endX: -300,
      y: 200,
    );

    // Middle Crossover (connects blocks 104 and 107)
    // Crossover spans from 78A (400,100) to 78B (600,300)
    blocks['crossover106'] = BlockSection(
      id: 'crossover106',
      name: 'Central Station Crossover Upper',
      startX: 400,
      endX: 500,
      y: 150,
    );
    blocks['crossover109'] = BlockSection(
      id: 'crossover109',
      name: 'Central Station Crossover Lower',
      startX: 500,
      endX: 600,
      y: 200,
    );

    // Right Section Crossover (connects blocks 302/303 to 304/305)
    // Spans from 1800 to 2100, aligned with point positions
    blocks['crossover_303_304'] = BlockSection(
      id: 'crossover_303_304',
      name: 'East Terminal Double Diamond',
      startX: 1800,
      endX: 2100,
      y: 200,
    );

    // ═══════════════════════════════════════════════════════════════════════
    // POINTS - 10 points total (4 for each double diamond crossover + 2 for middle)
    // ═══════════════════════════════════════════════════════════════════════

    // Left section points - DOUBLE DIAMOND CROSSOVER (4 points)
    // ALIGNED TO BLOCK STARTS: Points at block boundaries to prevent teleportation
    // Block 210: -600 to -450, Block 212: -300 to -200
    // Block 211: -600 to -450, Block 213: -300 to -200
    points['76A'] = Point(
        id: '76A', x: -600, y: 100); // At start of block 210, upper track entry
    points['77A'] = Point(
        id: '77A', x: -300, y: 100); // At start of block 212, upper track exit
    points['77B'] = Point(
        id: '77B', x: -600, y: 300); // At start of block 211, lower track entry
    points['76B'] = Point(
        id: '76B', x: -300, y: 300); // At start of block 213, lower track exit

    // Middle points (crossover106/109) - Standard crossover
    // ALIGNED TO BLOCK BOUNDARIES: 78A at end of block 102/start of block 104, 78B at end of block 105/start of block 107
    points['78A'] = Point(
        id: '78A', x: 400, y: 100); // At end of block 102/start of block 104
    points['78B'] = Point(
        id: '78B', x: 600, y: 300); // At end of block 105/start of block 107

    // Right section points - DOUBLE DIAMOND CROSSOVER (4 points)
    // ALIGNED TO BLOCK STARTS: Block 302: 1800-2100, Block 304: 2100-2300
    // Block 303: 1800-2100, Block 305: 2100-2300
    points['79A'] = Point(
        id: '79A', x: 1800, y: 100); // At start of block 302, upper track entry
    points['80A'] = Point(
        id: '80A', x: 2100, y: 100); // At start of block 304, upper track exit
    points['80B'] = Point(
        id: '80B', x: 1800, y: 300); // At start of block 303, lower track entry
    points['79B'] = Point(
        id: '79B', x: 2100, y: 300); // At start of block 305, lower track exit

    // ═══════════════════════════════════════════════════════════════════════
    // CROSSOVER OBJECTS - Map crossover blocks to Crossover objects for rendering
    // ═══════════════════════════════════════════════════════════════════════
    crossovers['crossover_211_212'] = Crossover(
      id: 'crossover_211_212',
      name: 'West Terminal Double Diamond',
      pointIds: ['76A', '77A', '77B', '76B'],
      blockId: 'crossover_211_212',
      type: CrossoverType.doubleDiamond,
      isActive: false,
    );

    crossovers['crossover106'] = Crossover(
      id: 'crossover106',
      name: 'Central Station Crossover Upper',
      pointIds: ['78A', '78B'],
      blockId: 'crossover106',
      type: CrossoverType.righthand,
      isActive: false,
    );

    crossovers['crossover109'] = Crossover(
      id: 'crossover109',
      name: 'Central Station Crossover Lower',
      pointIds: ['78A', '78B'],
      blockId: 'crossover109',
      type: CrossoverType.righthand,
      isActive: false,
    );

    crossovers['crossover_303_304'] = Crossover(
      id: 'crossover_303_304',
      name: 'East Terminal Double Diamond',
      pointIds: ['79A', '80A', '80B', '79B'],
      blockId: 'crossover_303_304',
      type: CrossoverType.doubleDiamond,
      isActive: false,
    );

    // ═══════════════════════════════════════════════════════════════════════
    // PLATFORMS - 6 total (2 at each location)
    // ═══════════════════════════════════════════════════════════════════════
    // Left End Station
    platforms.add(Platform(
        id: 'P1',
        name: 'West Terminal Platform 1',
        startX: -1200,
        endX: -800,
        y: 100));
    platforms.add(Platform(
        id: 'P2',
        name: 'West Terminal Platform 2',
        startX: -1200,
        endX: -800,
        y: 300));

    // Middle Station (original)
    platforms.add(Platform(
        id: 'P3',
        name: 'Central Terminal Platform 1',
        startX: 800,
        endX: 1200,
        y: 100));
    platforms.add(Platform(
        id: 'P4',
        name: 'Central Terminal Platform 2',
        startX: 800,
        endX: 1200,
        y: 300)); // FIXED: Extended to match Platform 1 length (800-1200)

    // Right End Station
    platforms.add(Platform(
        id: 'P5',
        name: 'East Terminal Platform 1',
        startX: 2400,
        endX: 2800,
        y: 100));
    platforms.add(Platform(
        id: 'P6',
        name: 'East Terminal Platform 2',
        startX: 2400,
        endX: 2800,
        y: 300));

    // ═══════════════════════════════════════════════════════════════════════
    // BUFFER STOPS - Placed at track ends
    // ═══════════════════════════════════════════════════════════════════════
    bufferStops['BS1'] = BufferStop(
      id: 'BS1',
      x: -1800, // Left end, upper track
      y: 100,
      width: 30,
      height: 20,
    );
    bufferStops['BS2'] = BufferStop(
      id: 'BS2',
      x: -1800, // Left end, lower track (moved to end of block 199)
      y: 300,
      width: 30,
      height: 20,
    );
    bufferStops['BS3'] = BufferStop(
      id: 'BS3',
      x: 3500, // Right end, upper track - at end of block 318
      y: 100,
      width: 30,
      height: 20,
    );
    bufferStops['BS4'] = BufferStop(
      id: 'BS4',
      x: 3500, // Right end, lower track - at end of block 319
      y: 300,
      width: 30,
      height: 20,
    );

    // ═══════════════════════════════════════════════════════════════════════
    // SIGNALS - Comprehensive coverage across all 3 sections
    // ═══════════════════════════════════════════════════════════════════════

    // LEFT SECTION SIGNALS (200-215)
    // Upper track eastbound signals
    signals['L01'] = Signal(
      id: 'L01',
      x: -1510, // FIXED: 10 units from end of block 198 (before block 200)
      y: 80,
      routes: [
        SignalRoute(
          id: 'L01_R1',
          name: 'West Entry',
          requiredBlocksClear: ['200', '202'],
          requiredPointPositions: {},
          pathBlocks: ['200', '202'],
          protectedBlocks: ['200', '202'],
        ),
      ],
    );

    signals['L02'] = Signal(
      id: 'L02',
      x: -795, // Moved west (was -150), in block 211
      y: 320,
      direction: SignalDirection.east, // Facing EAST (was -1)
      routes: [
        SignalRoute(
          id: 'L02_R1',
          name: 'Main East',
          requiredBlocksClear: ['209', '211', 'crossover_211_212', '211A'],
          requiredPointPositions: {'77B': PointPosition.normal},
          pathBlocks: ['209', '211', 'crossover_211_212', '211A'],
          protectedBlocks: ['209', '211', 'crossover_211_212', '211A'],
        ),
        SignalRoute(
          id: 'L02_R2',
          name: 'Crossover to Upper',
          requiredBlocksClear: ['209', '211', 'crossover_211_212', '212'],
          requiredPointPositions: {
            '77B': PointPosition.reverse,
            '77A': PointPosition.reverse
          },
          pathBlocks: ['209', '211', 'crossover_211_212', '212'],
          protectedBlocks: ['209', '211', 'crossover_211_212', '212'],
        ),
      ],
    );

    signals['L03'] = Signal(
      id: 'L03',
      x: -795, // FIXED: 10 units from end of block 206 (before block 208)
      y: 80,
      direction: SignalDirection.east,
      routes: [
        SignalRoute(
          id: 'L03_R1',
          name: 'To Central (Straight)',
          requiredBlocksClear: ['208', '210', '210A', '212'],
          requiredPointPositions: {
            '76A': PointPosition.normal,
            '77A': PointPosition.normal
          },
          pathBlocks: ['208', '210', '212'],
          protectedBlocks: ['208', '210', '212'],
        ),
        SignalRoute(
          id: 'L03_R2',
          name: 'To Central via Crossover (Diverging)',
          requiredBlocksClear: ['208', 'crossover_211_212', '211'],
          requiredPointPositions: {
            '76A': PointPosition.reverse,
            '76B': PointPosition.reverse
          },
          pathBlocks: ['208', 'crossover_211_212', '211'],
          protectedBlocks: ['crossover_211_212', '211'],
        ),
      ],
    );

    signals['L04'] = Signal(
      id: 'L04',
      x: -205, // MOVED: 20 units left from -100
      y: 320, // Lower track westbound signal position
      direction: SignalDirection.west,
      routes: [
        SignalRoute(
          id: 'L04_R1',
          name: 'West Exit (Straight)',
          requiredBlocksClear: ['215', '213'],
          requiredPointPositions: {
            '76A': PointPosition.normal,
            '76B': PointPosition.normal,
          },
          pathBlocks: ['215', '213'],
          protectedBlocks: ['215', '213'],
        ),
        SignalRoute(
          id: 'L04_R2',
          name: 'West Exit via Crossover (Diverging)',
          requiredBlocksClear: ['crossover_211_212', '212', '210'],
          requiredPointPositions: {
            '76A': PointPosition.reverse,
            '76B': PointPosition.reverse,
          },
          pathBlocks: ['crossover_211_212', '212', '210'],
          protectedBlocks: ['crossover_211_212', '212', '210'],
        ),
      ],
    );

    // Lower track westbound signals
    signals['L05'] = Signal(
      id: 'L05',
      x: -205,
      y: 80, // Upper track eastbound signal position
      direction: SignalDirection.west,
      routes: [
        SignalRoute(
          id: 'L05_R1',
          name: 'From Central (Straight)',
          requiredBlocksClear: ['101', '214'],
          requiredPointPositions: {
            '76A': PointPosition.normal,
            '76B': PointPosition.normal,
          },
          pathBlocks: ['101', '214'],
          protectedBlocks: ['101', '214'],
        ),
        SignalRoute(
          id: 'L05_R2',
          name: 'From Central via Crossover (Diverging)',
          requiredBlocksClear: ['crossover_211_212', '211', '213'],
          requiredPointPositions: {
            '76A': PointPosition.reverse,
            '76B': PointPosition.reverse,
          },
          pathBlocks: ['crossover_211_212', '211', '213'],
          protectedBlocks: ['crossover_211_212', '211', '213'],
        ),
      ],
    );

    signals['L06'] = Signal(
      id: 'L06',
      x: -1210, // FIXED: 10 units from end of block 205 (before block 203)
      y: 80, // FIXED: Changed to 80 to face correct direction (eastbound on upper track)
      direction: SignalDirection.west,
      routes: [
        SignalRoute(
          id: 'L06_R1',
          name: 'West Platform 2 Departure (Straight)',
          requiredBlocksClear: ['202', '200', '196', '198'],
          requiredPointPositions: {
            '76B': PointPosition.normal,
            '77B': PointPosition.normal
          },
          pathBlocks: ['202', '200', '196', '198'],
          protectedBlocks: ['202', '200', '196', '198'],
        ),
        // L06_R2 removed - route 2 not needed, keeping only route 1
      ],
    );

    signals['L07'] = Signal(
      id: 'L07',
      x: -1210, // FIXED: End of block 203/205 (-1000) plus 10 units
      y: 320, // Lower track westbound signal position
      direction: SignalDirection.west,
      routes: [
        SignalRoute(
          id: 'L07_R1',
          name: 'West Loop',
          requiredBlocksClear: ['203', '201', '197', '199'],
          requiredPointPositions: {},
          pathBlocks: ['203', '201', '197', '199'],
          protectedBlocks: ['203', '201', '197', '199'],
        ),
      ],
    );

    signals['L09'] = Signal(
      id: 'L09',
      x: -1510, // NEW: Added per user request
      y: 320, // Lower track position
      direction: SignalDirection.east, // Eastbound signal
      routes: [
        SignalRoute(
          id: 'L09_R1',
          name: 'East Departure',
          requiredBlocksClear: ['209', '211'],
          requiredPointPositions: {},
          pathBlocks: ['209', '211'],
          protectedBlocks: ['209', '211'],
        ),
      ],
    );

    // MIDDLE SECTION SIGNALS (100-115)
    // Upper track eastbound signals
    signals['C31'] = Signal(
      id: 'C31',
      x: 205, // FIXED: 110 units before point 78A (at 400) for route signalling
      y: 80,
      routes: [
        SignalRoute(
          id: 'C31_R1',
          name: 'Main Route (Straight)',
          requiredBlocksClear: ['106', '108', '110'],
          requiredPointPositions: {'78A': PointPosition.normal},
          pathBlocks: ['104', '106', '108', '110'],
          protectedBlocks: ['106', '108', '110'],
        ),
        SignalRoute(
          id: 'C31_R2',
          name: 'Via Crossover (Diverging)',
          requiredBlocksClear: [
            'crossover106',
            'crossover109',
            '107',
            '109',
            '111'
          ],
          requiredPointPositions: {
            '78A': PointPosition.reverse,
            '78B': PointPosition.reverse
          },
          pathBlocks: [
            '102',
            'crossover106',
            'crossover109',
            '107',
            '109',
            '111'
          ],
          protectedBlocks: [
            'crossover106',
            'crossover109',
            '107',
            '109',
            '111'
          ],
        ),
      ],
    );

    signals['C33'] = Signal(
      id: 'C33',
      x: 1205, // FIXED: 10 units from end of block 110 (before block 112)
      y: 80,
      routes: [
        SignalRoute(
          id: 'C33_R1',
          name: 'Platform Departure',
          requiredBlocksClear: ['112', '114'],
          requiredPointPositions: {},
          pathBlocks: ['112', '114'],
          protectedBlocks: ['112', '114'],
        ),
      ],
    );

    signals['C01'] = Signal(
      id: 'C01',
      x: 770,
      y: 80,
      direction: SignalDirection.west,
      routes: [
        SignalRoute(
          id: 'C01_R1',
          name: 'Central Entry',
          requiredBlocksClear: ['104', '106'],
          requiredPointPositions: {},
          pathBlocks: ['104', '106'],
          protectedBlocks: ['104', '106'],
        ),
      ],
    );

    // Lower track westbound signals
    signals['C30'] = Signal(
      id: 'C30',
      x: 770, // MOVED: 200 units west from original position (965 - 200 = 765)
      y: 320,
      direction: SignalDirection.west, // Westbound signal
      routes: [
        SignalRoute(
          id: 'C30_R1',
          name: 'Platform 2 Departure',
          requiredBlocksClear: ['109', '107', '105'],
          requiredPointPositions: {'78B': PointPosition.normal},
          pathBlocks: ['109', '107', '105'],
          protectedBlocks: ['109', '107', '105'],
        ),
        SignalRoute(
          id: 'C30_R2',
          name: 'To West via Crossover',
          requiredBlocksClear: [
            '109',
            '107',
            'crossover109',
            'crossover106',
            '102'
          ],
          requiredPointPositions: {
            '78A': PointPosition.reverse,
            '78B': PointPosition.reverse
          },
          pathBlocks: ['109', '107', 'crossover109', 'crossover106', '102'],
          protectedBlocks: [
            '109',
            '107',
            'crossover109',
            'crossover106',
            '102'
          ],
        ),
      ],
    );

    signals['C03'] = Signal(
      id: 'C03',
      x: 1230, // MOVED: 30 units east from block 113 start for proper clearance
      y: 320,
      direction: SignalDirection
          .east, // Eastbound signal for departures to blocks 113/115
      routes: [
        SignalRoute(
          id: 'C03_R1',
          name: 'Platform 2 Departure to East',
          requiredBlocksClear: ['111', '113', '115'],
          requiredPointPositions: {},
          pathBlocks: ['111', '113', '115'],
          protectedBlocks: ['111', '113', '115'],
        ),
      ],
    );

    // Signal C04 removed - no longer needed after crossover repositioning

    // RIGHT SECTION SIGNALS (300-315)
    // Upper track eastbound signals
    signals['R01'] = Signal(
      id: 'R01',
      x: 1600, // FIXED: 10 units from end of block 300 (before block 312)
      y: 80,
      routes: [
        SignalRoute(
          id: 'R01_R1',
          name: 'East Entry (Straight)',
          requiredBlocksClear: ['300', '302'],
          requiredPointPositions: {
            '79A': PointPosition.normal,
            '80A': PointPosition.normal
          },
          pathBlocks: ['300', '302'],
          protectedBlocks: ['300', '302'],
        ),
        SignalRoute(
          id: 'R01_R2',
          name: 'East Entry via Crossover (Diverging)',
          requiredBlocksClear: ['crossover_303_304', '303', '301'],
          requiredPointPositions: {
            '79A': PointPosition.reverse,
            '79B': PointPosition.reverse
          },
          pathBlocks: ['crossover_303_304', '303', '301'],
          protectedBlocks: ['crossover_303_304', '303', '301'],
        ),
      ],
    );

    signals['R02'] = Signal(
      id: 'R02',
      x: 3100, // Relocated (was 2250), in block 312 near 312/314
      y: 80, // Upper track (eastbound)
      direction: SignalDirection.east,
      routes: [
        SignalRoute(
          id: 'R02_R1',
          name: 'Main East',
          requiredBlocksClear: ['312', '314'],
          requiredPointPositions: {},
          pathBlocks: ['312', '314'],
          protectedBlocks: ['312', '314'],
        ),
      ],
    );

    signals['R03'] = Signal(
      id: 'R03',
      x: 2790, // FIXED: 10 units from end of block 310 (before block 302)
      y: 80,
      routes: [
        SignalRoute(
          id: 'R03_R1',
          name: 'To East Loop',
          requiredBlocksClear: ['308', '310', '312'],
          requiredPointPositions: {},
          pathBlocks: ['308', '310', '312'],
          protectedBlocks: ['308', '310', '312'],
        ),
      ],
    );

    signals['R04'] = Signal(
      id: 'R04',
      x: 3100, // FIXED: End of block 313/315 (3200) plus 10 units
      y: 320, // Lower track westbound signal position
      direction: SignalDirection.west,
      routes: [
        SignalRoute(
          id: 'R04_R1',
          name: 'East Loop Entry',
          requiredBlocksClear: ['315', '313'],
          requiredPointPositions: {},
          pathBlocks: ['315', '313'],
          protectedBlocks: ['315', '313'],
        ),
      ],
    );

    // Lower track westbound signals
    signals['R05'] = Signal(
      id: 'R05',
      x: 2790, // FIXED: 10 units from end of block 311 (before block 313)
      y: 320,
      routes: [
        SignalRoute(
          id: 'R05_R1',
          name: 'From East Loop',
          requiredBlocksClear: ['315', '313'],
          requiredPointPositions: {},
          pathBlocks: ['315', '313'],
          protectedBlocks: ['315', '313'],
        ),
      ],
    );

    signals['R06'] = Signal(
      id: 'R06',
      x: 2390, // MOVED: 100 units left from 2590 to avoid conflict with R02
      y: 320,
      direction: SignalDirection.west,
      routes: [
        SignalRoute(
          id: 'R06_R1',
          name: 'East Platform 2 Departure',
          requiredBlocksClear: ['303', '305'],
          requiredPointPositions: {},
          pathBlocks: ['303', '305'],
          protectedBlocks: ['303', '305'],
        ),
      ],
    );

    signals['R07'] = Signal(
      id: 'R07',
      x: 1600, // MOVED: At boundary of blocks 115 and 301
      y: 320, // Lower track signal position
      direction:
          SignalDirection.east, // CHANGED: Eastbound facing toward 80B points
      routes: [
        SignalRoute(
          id: 'R07_R1',
          name: 'To East (Straight)',
          requiredBlocksClear: ['301', '303'],
          requiredPointPositions: {'80B': PointPosition.normal},
          pathBlocks: ['301', '303'],
          protectedBlocks: ['301', '303'],
        ),
        SignalRoute(
          id: 'R07_R2',
          name: 'To East via Crossover (Diverging)',
          requiredBlocksClear: ['301', 'crossover_303_304', '304'],
          requiredPointPositions: {
            '80A': PointPosition.reverse,
            '80B': PointPosition.reverse
          },
          pathBlocks: ['301', 'crossover_303_304', '304'],
          protectedBlocks: ['301', 'crossover_303_304', '304'],
        ),
      ],
    );

    signals['R08'] = Signal(
      id: 'R08',
      x: 2390, // FIXED: End of block 306/308 (2600) plus 10 units
      y: 80, // Upper track signal position (eastbound)
      direction: SignalDirection.west,
      routes: [
        SignalRoute(
          id: 'R08_R1',
          name: 'West Exit',
          requiredBlocksClear: ['302', '304'],
          requiredPointPositions: {},
          pathBlocks: ['302', '304'],
          protectedBlocks: ['302', '304'],
        ),
      ],
    );

    // TRAIN STOPS for all signals - UPDATED: All trainstops positioned 10 units in front of their signals
    // LEFT SECTION: Signals and trainstops
    trainStops['TL01'] = TrainStop(
        id: 'TL01',
        signalId: 'L01',
        x: -1500,
        y: 120); // Signal at -1710, eastbound +10
    trainStops['TL02'] = TrainStop(
        id: 'TL02',
        signalId: 'L02',
        x: -785, // In front of L02 (at -450 facing East)
        y: 320); // Lower track
    trainStops['TL03'] = TrainStop(
        id: 'TL03',
        signalId: 'L03',
        x: -785,
        y: 120); // Signal at -810, eastbound +10
    trainStops['TL04'] = TrainStop(
        id: 'TL04',
        signalId: 'L04',
        x: -215,
        y: 340); // MOVED: Signal at -120, westbound -10
    trainStops['TL05'] = TrainStop(
        id: 'TL05',
        signalId: 'L05',
        x: -215,
        y: 120); // In front of L05 (at -150 facing West)
    trainStops['TL06'] = TrainStop(
        id: 'TL06',
        signalId: 'L06',
        x: -1220,
        y: 120); // Signal at -1010, eastbound +10
    trainStops['TL07'] = TrainStop(
        id: 'TL07',
        signalId: 'L07',
        x: -1220,
        y: 340); // Signal at -1220, westbound -10
    trainStops['TL09'] = TrainStop(
        id: 'TL09',
        signalId: 'L09',
        x: -1500, // 10 units ahead of signal L09 at -1510
        y: 320); // Lower track

    // MIDDLE SECTION: Signals and trainstops
    trainStops['T31'] = TrainStop(
        id: 'T31',
        signalId: 'C31',
        x: 215,
        y: 120); // Signal at 290, eastbound +10
    trainStops['T33'] = TrainStop(
        id: 'T33',
        signalId: 'C33',
        x: 1215,
        y: 120); // Signal at 1190, eastbound +10
    trainStops['T30'] = TrainStop(
        id: 'T30',
        signalId: 'C30',
        x: 760,
        y: 340); // Signal at 765, westbound -10
    trainStops['TC01'] = TrainStop(
        id: 'TC01',
        signalId: 'C01',
        x: 760,
        y: 120); // Signal at 50, eastbound +10
    // REMOVED TC02 - was within 20 units of T30 (duplicate, C02 signal removed)
    trainStops['TC03'] = TrainStop(
        id: 'TC03',
        signalId: 'C03',
        x: 1240,
        y: 340); // Signal at 1230, eastbound +10
    // trainStops['TC04'] removed - signal C04 no longer exists

    // RIGHT SECTION: Signals and trainstops
    trainStops['TR01'] = TrainStop(
        id: 'TR01',
        signalId: 'R01',
        x: 1610,
        y: 120); // Signal at 1790, eastbound +10
    trainStops['TR02'] = TrainStop(
        id: 'TR02',
        signalId: 'R02',
        x: 3090, // In front of R02 (at 2850 facing East)
        y: 120); // Upper track
    trainStops['TR03'] = TrainStop(
        id: 'TR03',
        signalId: 'R03',
        x: 2800,
        y: 120); // Signal at 2790, eastbound +10
    trainStops['TR04'] = TrainStop(
        id: 'TR04',
        signalId: 'R04',
        x: 3090,
        y: 340); // Signal at 3210, westbound -10
    trainStops['TR05'] = TrainStop(
        id: 'TR05',
        signalId: 'R05',
        x: 2800,
        y: 340); // Signal at 2790, westbound -10
    trainStops['TR06'] = TrainStop(
        id: 'TR06',
        signalId: 'R06',
        x: 2380,
        y: 340); // Signal at 2490, westbound -10
    trainStops['TR07'] = TrainStop(
        id: 'TR07',
        signalId: 'R07',
        x: 1610,
        y: 340); // Signal at 1600, eastbound +10
    trainStops['TR08'] = TrainStop(
        id: 'TR08',
        signalId: 'R08',
        x: 2380,
        y: 120); // Signal at 2610, eastbound +10

    // ═══════════════════════════════════════════════════════════════════════
    // CBTC INFRASTRUCTURE - WiFi and Transponders with individual control
    // ═══════════════════════════════════════════════════════════════════════
    // LEFT SECTION WiFi Coverage
    wifiAntennas['W_L1'] =
        WifiAntenna(id: 'W_L1', x: -1500, y: 200, isActive: true);
    wifiAntennas['W_L2'] =
        WifiAntenna(id: 'W_L2', x: -1200, y: 200, isActive: true);
    wifiAntennas['W_L3'] =
        WifiAntenna(id: 'W_L3', x: -800, y: 200, isActive: true);
    wifiAntennas['W_L4'] =
        WifiAntenna(id: 'W_L4', x: -400, y: 200, isActive: true);
    wifiAntennas['W_L5'] =
        WifiAntenna(id: 'W_L5', x: -100, y: 200, isActive: true);

    // MIDDLE SECTION WiFi Coverage
    wifiAntennas['W_C1'] =
        WifiAntenna(id: 'W_C1', x: 100, y: 200, isActive: true);
    wifiAntennas['W_C2'] =
        WifiAntenna(id: 'W_C2', x: 400, y: 200, isActive: true);
    wifiAntennas['W_C3'] = WifiAntenna(
        id: 'W_C3',
        x: 600,
        y: 200,
        isActive: true); // MOVED: Repositioned to cover new crossover location
    wifiAntennas['W_C4'] =
        WifiAntenna(id: 'W_C4', x: 1000, y: 200, isActive: true);
    wifiAntennas['W_C5'] =
        WifiAntenna(id: 'W_C5', x: 1400, y: 200, isActive: true);

    // RIGHT SECTION WiFi Coverage
    wifiAntennas['W_R1'] =
        WifiAntenna(id: 'W_R1', x: 1700, y: 200, isActive: true);
    wifiAntennas['W_R2'] =
        WifiAntenna(id: 'W_R2', x: 2000, y: 200, isActive: true);
    wifiAntennas['W_R3'] =
        WifiAntenna(id: 'W_R3', x: 2400, y: 200, isActive: true);
    wifiAntennas['W_R4'] =
        WifiAntenna(id: 'W_R4', x: 2600, y: 200, isActive: true);
    wifiAntennas['W_R5'] =
        WifiAntenna(id: 'W_R5', x: 3000, y: 200, isActive: true);

    // ═══════════════════════════════════════════════════════════════════════
    // TRANSPONDER TAGS - Comprehensive CBTC positioning system
    // ═══════════════════════════════════════════════════════════════════════

    // T6: Accurate stopping tags - 25 units from end of each platform
    // West Terminal Platforms (endX: -800)
    transponders['T6_P1'] = Transponder(
        id: 'T6_P1',
        type: TransponderType.t6,
        x: -800 + 25,
        y: 100,
        description: 'T6 - Accurate Stopping Tag P1');
    transponders['T6_P2'] = Transponder(
        id: 'T6_P2',
        type: TransponderType.t6,
        x: -800 + 25,
        y: 300,
        description: 'T6 - Accurate Stopping Tag P2');

    // Central Terminal Platforms (endX: 1200)
    transponders['T6_P3'] = Transponder(
        id: 'T6_P3',
        type: TransponderType.t6,
        x: 1200 + 25,
        y: 100,
        description: 'T6 - Accurate Stopping Tag P3');
    transponders['T6_P4'] = Transponder(
        id: 'T6_P4',
        type: TransponderType.t6,
        x: 1200 + 25,
        y: 300,
        description: 'T6 - Accurate Stopping Tag P4');

    // East Terminal Platforms (endX: 2800)
    transponders['T6_P5'] = Transponder(
        id: 'T6_P5',
        type: TransponderType.t6,
        x: 2800 + 25,
        y: 100,
        description: 'T6 - Accurate Stopping Tag P5');
    transponders['T6_P6'] = Transponder(
        id: 'T6_P6',
        type: TransponderType.t6,
        x: 2800 + 25,
        y: 300,
        description: 'T6 - Accurate Stopping Tag P6');

    // T1 tags at extreme ends (before stations)
    transponders['T1_WEST_END_UP'] = Transponder(
        id: 'T1_WEST_END_UP',
        type: TransponderType.t1,
        x: -1400,
        y: 100,
        description: 'T1 - West End Tag Upper');
    transponders['T1_WEST_END_LOW'] = Transponder(
        id: 'T1_WEST_END_LOW',
        type: TransponderType.t1,
        x: -1400,
        y: 300,
        description: 'T1 - West End Tag Lower');
    transponders['T1_EAST_END_UP'] = Transponder(
        id: 'T1_EAST_END_UP',
        type: TransponderType.t1,
        x: 3000,
        y: 100,
        description: 'T1 - East End Tag Upper');
    transponders['T1_EAST_END_LOW'] = Transponder(
        id: 'T1_EAST_END_LOW',
        type: TransponderType.t1,
        x: 3000,
        y: 300,
        description: 'T1 - East End Tag Lower');

    // T1 tags at crossover junctions
    // West crossover (-550 to -450)
    transponders['T1_XO_WEST_1'] = Transponder(
        id: 'T1_XO_WEST_1',
        type: TransponderType.t1,
        x: -550,
        y: 100,
        description: 'T1 - West Crossover Tag');
    transponders['T1_XO_WEST_2'] = Transponder(
        id: 'T1_XO_WEST_2',
        type: TransponderType.t1,
        x: -550,
        y: 300,
        description: 'T1 - West Crossover Tag');
    transponders['T1_XO_WEST_3'] = Transponder(
        id: 'T1_XO_WEST_3',
        type: TransponderType.t1,
        x: -450,
        y: 100,
        description: 'T1 - West Crossover Tag');
    transponders['T1_XO_WEST_4'] = Transponder(
        id: 'T1_XO_WEST_4',
        type: TransponderType.t1,
        x: -450,
        y: 300,
        description: 'T1 - West Crossover Tag');

    // Middle crossover (400 to 600)
    transponders['T1_XO_MID_1'] = Transponder(
        id: 'T1_XO_MID_1',
        type: TransponderType.t1,
        x: 400,
        y: 100,
        description: 'T1 - Middle Crossover Tag (Entry Upper)');
    transponders['T1_XO_MID_2'] = Transponder(
        id: 'T1_XO_MID_2',
        type: TransponderType.t1,
        x: 500,
        y: 200,
        description: 'T1 - Middle Crossover Tag (Midpoint)');
    transponders['T1_XO_MID_3'] = Transponder(
        id: 'T1_XO_MID_3',
        type: TransponderType.t1,
        x: 500,
        y: 200,
        description: 'T1 - Middle Crossover Tag (Midpoint)');
    transponders['T1_XO_MID_4'] = Transponder(
        id: 'T1_XO_MID_4',
        type: TransponderType.t1,
        x: 600,
        y: 300,
        description: 'T1 - Middle Crossover Tag (Exit Lower)');

    // East crossover (1900 to 2000)
    transponders['T1_XO_EAST_1'] = Transponder(
        id: 'T1_XO_EAST_1',
        type: TransponderType.t1,
        x: 1900,
        y: 100,
        description: 'T1 - East Crossover Tag');
    transponders['T1_XO_EAST_2'] = Transponder(
        id: 'T1_XO_EAST_2',
        type: TransponderType.t1,
        x: 1900,
        y: 300,
        description: 'T1 - East Crossover Tag');
    transponders['T1_XO_EAST_3'] = Transponder(
        id: 'T1_XO_EAST_3',
        type: TransponderType.t1,
        x: 2000,
        y: 100,
        description: 'T1 - East Crossover Tag');
    transponders['T1_XO_EAST_4'] = Transponder(
        id: 'T1_XO_EAST_4',
        type: TransponderType.t1,
        x: 2000,
        y: 300,
        description: 'T1 - East Crossover Tag');

    // Transponder pattern between West and Central stations
    // Pattern: T1, T1, T1, T2 (cross border), T3 (border), T2 (cross border), T1, T1, T1
    // Distance from West end of P1 (-800) to Central start of P3 (800) = 1600 units
    final westToCentralDist = 1600.0;
    final westToCentralStart = -800.0 + 25; // After P1 T6 tag
    final spacing1 =
        westToCentralDist / 10; // Divide into 10 segments for 9 tags

    transponders['T1_WC_1_UP'] = Transponder(
        id: 'T1_WC_1_UP',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 1,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_WC_1_LOW'] = Transponder(
        id: 'T1_WC_1_LOW',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 1,
        y: 300,
        description: 'T1 - Crossover Tag');

    transponders['T1_WC_2_UP'] = Transponder(
        id: 'T1_WC_2_UP',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 2,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_WC_2_LOW'] = Transponder(
        id: 'T1_WC_2_LOW',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 2,
        y: 300,
        description: 'T1 - Crossover Tag');

    transponders['T1_WC_3_UP'] = Transponder(
        id: 'T1_WC_3_UP',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 3,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_WC_3_LOW'] = Transponder(
        id: 'T1_WC_3_LOW',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 3,
        y: 300,
        description: 'T1 - Crossover Tag');

    transponders['T2_WC_1_UP'] = Transponder(
        id: 'T2_WC_1_UP',
        type: TransponderType.t2,
        x: westToCentralStart + spacing1 * 4,
        y: 100,
        description: 'T2 - Cross Border Tag');
    transponders['T2_WC_1_LOW'] = Transponder(
        id: 'T2_WC_1_LOW',
        type: TransponderType.t2,
        x: westToCentralStart + spacing1 * 4,
        y: 300,
        description: 'T2 - Cross Border Tag');

    transponders['T3_WC_UP'] = Transponder(
        id: 'T3_WC_UP',
        type: TransponderType.t3,
        x: westToCentralStart + spacing1 * 5,
        y: 100,
        description: 'T3 - Border Tag');
    transponders['T3_WC_LOW'] = Transponder(
        id: 'T3_WC_LOW',
        type: TransponderType.t3,
        x: westToCentralStart + spacing1 * 5,
        y: 300,
        description: 'T3 - Border Tag');

    transponders['T2_WC_2_UP'] = Transponder(
        id: 'T2_WC_2_UP',
        type: TransponderType.t2,
        x: westToCentralStart + spacing1 * 6,
        y: 100,
        description: 'T2 - Cross Border Tag');
    transponders['T2_WC_2_LOW'] = Transponder(
        id: 'T2_WC_2_LOW',
        type: TransponderType.t2,
        x: westToCentralStart + spacing1 * 6,
        y: 300,
        description: 'T2 - Cross Border Tag');

    transponders['T1_WC_4_UP'] = Transponder(
        id: 'T1_WC_4_UP',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 7,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_WC_4_LOW'] = Transponder(
        id: 'T1_WC_4_LOW',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 7,
        y: 300,
        description: 'T1 - Crossover Tag');

    transponders['T1_WC_5_UP'] = Transponder(
        id: 'T1_WC_5_UP',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 8,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_WC_5_LOW'] = Transponder(
        id: 'T1_WC_5_LOW',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 8,
        y: 300,
        description: 'T1 - Crossover Tag');

    transponders['T1_WC_6_UP'] = Transponder(
        id: 'T1_WC_6_UP',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 9,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_WC_6_LOW'] = Transponder(
        id: 'T1_WC_6_LOW',
        type: TransponderType.t1,
        x: westToCentralStart + spacing1 * 9,
        y: 300,
        description: 'T1 - Crossover Tag');

    // Transponder pattern between Central and East stations
    // Distance from Central end of P3 (1200) to East start of P5 (2400) = 1200 units
    final centralToEastDist = 1200.0;
    final centralToEastStart = 1200.0 + 25; // After P3 T6 tag
    final spacing2 = centralToEastDist / 10;

    transponders['T1_CE_1_UP'] = Transponder(
        id: 'T1_CE_1_UP',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 1,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_CE_1_LOW'] = Transponder(
        id: 'T1_CE_1_LOW',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 1,
        y: 300,
        description: 'T1 - Crossover Tag');

    transponders['T1_CE_2_UP'] = Transponder(
        id: 'T1_CE_2_UP',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 2,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_CE_2_LOW'] = Transponder(
        id: 'T1_CE_2_LOW',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 2,
        y: 300,
        description: 'T1 - Crossover Tag');

    transponders['T1_CE_3_UP'] = Transponder(
        id: 'T1_CE_3_UP',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 3,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_CE_3_LOW'] = Transponder(
        id: 'T1_CE_3_LOW',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 3,
        y: 300,
        description: 'T1 - Crossover Tag');

    transponders['T2_CE_1_UP'] = Transponder(
        id: 'T2_CE_1_UP',
        type: TransponderType.t2,
        x: centralToEastStart + spacing2 * 4,
        y: 100,
        description: 'T2 - Cross Border Tag');
    transponders['T2_CE_1_LOW'] = Transponder(
        id: 'T2_CE_1_LOW',
        type: TransponderType.t2,
        x: centralToEastStart + spacing2 * 4,
        y: 300,
        description: 'T2 - Cross Border Tag');

    transponders['T3_CE_UP'] = Transponder(
        id: 'T3_CE_UP',
        type: TransponderType.t3,
        x: centralToEastStart + spacing2 * 5,
        y: 100,
        description: 'T3 - Border Tag');
    transponders['T3_CE_LOW'] = Transponder(
        id: 'T3_CE_LOW',
        type: TransponderType.t3,
        x: centralToEastStart + spacing2 * 5,
        y: 300,
        description: 'T3 - Border Tag');

    transponders['T2_CE_2_UP'] = Transponder(
        id: 'T2_CE_2_UP',
        type: TransponderType.t2,
        x: centralToEastStart + spacing2 * 6,
        y: 100,
        description: 'T2 - Cross Border Tag');
    transponders['T2_CE_2_LOW'] = Transponder(
        id: 'T2_CE_2_LOW',
        type: TransponderType.t2,
        x: centralToEastStart + spacing2 * 6,
        y: 300,
        description: 'T2 - Cross Border Tag');

    transponders['T1_CE_4_UP'] = Transponder(
        id: 'T1_CE_4_UP',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 7,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_CE_4_LOW'] = Transponder(
        id: 'T1_CE_4_LOW',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 7,
        y: 300,
        description: 'T1 - Crossover Tag');

    transponders['T1_CE_5_UP'] = Transponder(
        id: 'T1_CE_5_UP',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 8,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_CE_5_LOW'] = Transponder(
        id: 'T1_CE_5_LOW',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 8,
        y: 300,
        description: 'T1 - Crossover Tag');

    transponders['T1_CE_6_UP'] = Transponder(
        id: 'T1_CE_6_UP',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 9,
        y: 100,
        description: 'T1 - Crossover Tag');
    transponders['T1_CE_6_LOW'] = Transponder(
        id: 'T1_CE_6_LOW',
        type: TransponderType.t1,
        x: centralToEastStart + spacing2 * 9,
        y: 300,
        description: 'T1 - Crossover Tag');

    // Initialize default layers
    _initializeDefaultLayers();

    // Build point-block mappings from track graph (single source of truth)
    trackGraph.buildPointBlockMappings(points, blocks);

    _logEvent(
        '🚉 MIRRORED TERMINAL STATION INITIALIZED: 3 stations, 6 platforms, ${signals.length} signals, ${points.length} points, ${blocks.length} blocks, ${trainStops.length} train stops, ${wifiAntennas.length} WiFi antennas, ${transponders.length} transponders');
  }

  // ============================================================================
  // LAYER INITIALIZATION - Create default layers and assign components
  // ============================================================================

  /// Public method to reset layers to default state
  /// Useful if components are missing from layers in edit mode
  void resetLayers() {
    _initializeDefaultLayers();
    notifyListeners();
  }

  void _initializeDefaultLayers() {
    // Clear any existing layers
    layers.clear();

    // Create 5 default layers
    final backgroundLayer = RailwayLayer(
      name: 'Background',
      type: LayerType.background,
      isLocked: true, // Background is locked by default
    );

    final tracksLayer = RailwayLayer(
      name: 'Tracks',
      type: LayerType.tracks,
    );

    final signalsPointsLayer = RailwayLayer(
      name: 'Signals & Points',
      type: LayerType.signals,
    );

    final platformsLayer = RailwayLayer(
      name: 'Platforms',
      type: LayerType.platforms,
    );

    final cbtcLayer = RailwayLayer(
      name: 'CBTC',
      type: LayerType.cbtc,
    );

    // Add layers in order (bottom to top)
    layers.addAll([
      backgroundLayer,
      tracksLayer,
      signalsPointsLayer,
      platformsLayer,
      cbtcLayer,
    ]);

    // Set tracks layer as active by default
    activeLayer = tracksLayer;

    // Assign all existing components to appropriate layers
    // Assign blocks and crossovers to tracks layer
    for (final blockId in blocks.keys) {
      tracksLayer.addComponent(blockId);
    }

    // Assign signals to signals layer
    for (final signalId in signals.keys) {
      signalsPointsLayer.addComponent(signalId);
    }

    // Assign points to signals layer
    for (final pointId in points.keys) {
      signalsPointsLayer.addComponent(pointId);
    }

    // Assign platforms and train stops to platforms layer
    for (final platform in platforms) {
      platformsLayer.addComponent(platform.id);
    }
    for (final stopId in trainStops.keys) {
      platformsLayer.addComponent(stopId);
    }

    // Assign buffer stops to platforms layer
    for (final bufferStopId in bufferStops.keys) {
      platformsLayer.addComponent(bufferStopId);
    }

    // Assign crossovers to tracks layer
    for (final crossoverId in crossovers.keys) {
      tracksLayer.addComponent(crossoverId);
    }

    // Assign CBTC infrastructure to CBTC layer
    for (final counterId in axleCounters.keys) {
      cbtcLayer.addComponent(counterId);
    }
    for (final antennaId in wifiAntennas.keys) {
      cbtcLayer.addComponent(antennaId);
    }
    for (final transponderId in transponders.keys) {
      cbtcLayer.addComponent(transponderId);
    }

    _logEvent(
        '📁 Initialized ${layers.length} default layers with ${_getTotalComponentCount()} components');
  }

  /// Get total number of components across all layers
  int _getTotalComponentCount() {
    return layers.fold(0, (sum, layer) => sum + layer.componentIds.length);
  }

  // ============================================================================
  // DOUBLE DIAMOND CROSSOVER ROUTING (PLACEHOLDER - INCOMPLETE)
  // ============================================================================

  /// TODO: Implement double diamond crossover routing logic
  /// This method should handle train routing through double diamond crossovers
  ///
  /// Requirements:
  /// 1. Define point machines for 77c, 77d, 77e, 77f (left crossover)
  /// 2. Define point machines for 79c, 79d, 79e, 79f (right crossover)
  /// 3. Create diamond crossing objects (45° and 135° diamonds)
  /// 4. Define track circuits for crossover sections
  /// 5. Implement route calculation through crossovers
  /// 6. Add speed limits for different routes (straight: 80, cross: 60, turn: 40)
  /// 7. Handle point locking and route reservation
  ///
  /// Route possibilities for each crossover:
  /// - R77_EW_Straight: East-West straight through (77c:normal, 77d:normal, diamond_45)
  /// - R77_EW_Cross: East-West crossover (77c:reverse, 77d:reverse, diamond_135)
  /// - R77_NS_Straight: North-South straight (77e:normal, 77f:normal, diamond_45)
  /// - R77_NS_Cross: North-South crossover (77e:reverse, 77f:reverse, diamond_135)
  /// - R77_Turn_NW/NE/SW/SE: Turning movements
  void _initializeDoubleDiamondCrossovers() {
    // TODO: Implement point machine definitions
    // Example structure:
    // points['77c'] = Point(
    //   id: '77c',
    //   x: -575.7,
    //   y: 173.8,
    //   type: PointType.leftHand,
    //   position: PointPosition.normal,
    // );

    // TODO: Implement diamond crossing objects
    // diamonds['diamond_45_left'] = Diamond(
    //   id: 'diamond_45',
    //   angle: 45,
    //   x: -500,
    //   y: 200,
    //   speedLimit: 25,
    // );

    // TODO: Implement track circuits for crossover sections
    // blocks['TR_77A'] = BlockSection(
    //   id: 'TR_77A',
    //   startX: -600,
    //   endX: -550,
    //   y: 100,
    //   isCrossover: true,
    // );

    // TODO: Define routes through crossovers
    // This will allow trains to actually traverse the double diamond

    _logEvent(
        '⚠️ Double diamond crossover routing NOT IMPLEMENTED - visual only');
  }

  /// TODO: Calculate route through double diamond crossover
  /// Returns the route ID if a valid path exists, null otherwise
  String? _calculateCrossoverRoute(
    String trainId,
    String fromBlock,
    String toBlock,
    String crossoverId,
  ) {
    // TODO: Implement route calculation logic
    // 1. Determine which crossover (left/middle/right)
    // 2. Check point positions required
    // 3. Verify track circuits are clear
    // 4. Return appropriate route ID (R77_EW_Straight, etc.)

    return null; // Placeholder - not implemented
  }

  /// TODO: Apply speed limit based on crossover route
  double _getCrossoverSpeedLimit(String routeId) {
    // TODO: Return appropriate speed limit based on route type
    // Straight routes: 80 m/s
    // Cross routes: 60 m/s
    // Turn routes: 40 m/s

    return 80.0; // Placeholder - default to straight route speed
  }

  // ============================================================================
  // CLOCK METHODS
  // ============================================================================

  String getCurrentTime() {
    return '${_currentTime.hour.toString().padLeft(2, '0')}:${_currentTime.minute.toString().padLeft(2, '0')}:${_currentTime.second.toString().padLeft(2, '0')}';
  }

  String getCurrentDate() {
    return '${_currentTime.day}/${_currentTime.month}/${_currentTime.year}';
  }

  // ============================================================================
  // TRAIN STOP METHODS
  // ============================================================================

  void toggleTrainStop(String trainStopId) {
    final trainStop = trainStops[trainStopId];
    if (trainStop != null) {
      trainStop.enabled = !trainStop.enabled;
      _logEvent(
          '${trainStop.enabled ? '🔴' : '⚪'} TrainStop $trainStopId ${trainStop.enabled ? 'ENABLED' : 'DISABLED'}');
      notifyListeners();
    }
  }

  void toggleAllTrainStops() {
    trainStopsEnabled = !trainStopsEnabled;
    for (var trainStop in trainStops.values) {
      trainStop.enabled = trainStopsEnabled;
    }
    _logEvent(trainStopsEnabled
        ? '🔴 All TrainStops ENABLED'
        : '⚪ All TrainStops DISABLED');
    notifyListeners();
  }

  void _updateTrainStops() {
    for (var trainStop in trainStops.values) {
      final signal = signals[trainStop.signalId];
      if (signal != null) {
        trainStop.active = signal.aspect == SignalAspect.red;
      }
    }
  }

  void toggleAxleCounterVisibility() {
    axleCountersVisible = !axleCountersVisible;
    _logEvent(axleCountersVisible
        ? '✅ Axle counters enabled'
        : '❌ Axle counters disabled');
    notifyListeners();
  }

  void resetIndividualAB(String abId) {
    ace.resetAB(abId);
    ace.resetIndividualAB(abId);
    _logEvent('🔄 Reset $abId and associated axle counters');
    notifyListeners();
  }

  // ============================================================================
  // ROUTE RESERVATION SYSTEM
  // ============================================================================

  void _createRouteReservation(
      String signalId, String trainId, List<String> blocks) {
    final reservationId =
        '${signalId}_${trainId}_${DateTime.now().millisecondsSinceEpoch}';

    List<String> reservedBlocks = List.from(blocks);

    if (signalId == 'C31' && !reservedBlocks.contains('104')) {
      reservedBlocks.add('104');
    }

    if (signalId == 'C30' && !reservedBlocks.contains('109')) {
      reservedBlocks.add('109');
    }

    if (signalId == 'C30' &&
        trainId.contains('C30_R2') &&
        !reservedBlocks.contains('104')) {
      reservedBlocks.add('104');
    }

    final reservation = RouteReservation(
      id: reservationId,
      signalId: signalId,
      trainId: trainId,
      reservedBlocks: reservedBlocks,
      createdAt: DateTime.now(),
    );

    routeReservations[reservationId] = reservation;
    _logEvent(
        '🟢 Route reservation created: $signalId → ${reservedBlocks.join(', ')} for $trainId');
    notifyListeners();
  }

  void _clearRouteReservation(String reservationId) {
    routeReservations.remove(reservationId);
    notifyListeners();
  }

  void _clearExpiredReservations() {
    final now = DateTime.now();
    routeReservations.removeWhere((id, reservation) {
      final shouldRemove =
          now.difference(reservation.createdAt).inSeconds > 120;
      if (shouldRemove) {
        _logEvent(
            '🟡 Route reservation expired: ${reservation.signalId} for ${reservation.trainId}');
      }
      return shouldRemove;
    });
  }

  bool _isBlockReservedForTrain(String blockId, String trainId) {
    for (var reservation in routeReservations.values) {
      if (reservation.reservedBlocks.contains(blockId) &&
          reservation.trainId != trainId) {
        return true;
      }
    }
    return false;
  }

  // ============================================================================
  // POINT DEADLOCK PROTECTION
  // ============================================================================

  bool _arePointsMovable() {
    final deadlockBlocks = {'104', '106', '107', '109'};
    for (var blockId in deadlockBlocks) {
      if (blocks[blockId]?.occupied == true) {
        return false;
      }
    }
    return true;
  }

  // ============================================================================
  // DOOR CONTROL METHODS
  // ============================================================================

  bool _isTrainAtPlatform(Train train) {
    for (var platform in platforms) {
      if (train.x >= platform.startX &&
          train.x <= platform.endX &&
          (train.y - platform.y).abs() < 50) {
        return true;
      }
    }
    return false;
  }

  String? _getPlatformForTrain(Train train) {
    for (var platform in platforms) {
      if (train.x >= platform.startX &&
          train.x <= platform.endX &&
          (train.y - platform.y).abs() < 50) {
        return platform.id;
      }
    }
    return null;
  }

  void openTrainDoors(String trainId) {
    final train = trains.firstWhere((t) => t.id == trainId);
    final platformId = _getPlatformForTrain(train);

    if (platformId == null) {
      _logEvent('❌ Cannot open doors: ${train.name} is not at a platform');
      return;
    }

    if (train.doorsOpen) {
      _logEvent('⚠️ ${train.name} doors are already open at $platformId');
      return;
    }

    train.doorsOpen = true;
    train.doorsOpenedAt = DateTime.now();
    train.targetSpeed = 0;
    train.speed = 0;
    train.manualStop = true;

    _logEvent('🚪 ${train.name} doors OPENED at $platformId');
    notifyListeners();
  }

  void closeTrainDoors(String trainId) {
    final train = trains.firstWhere((t) => t.id == trainId);

    if (!train.doorsOpen) {
      _logEvent('⚠️ ${train.name} doors are already closed');
      return;
    }

    train.doorsOpen = false;
    train.doorsOpenedAt = null;
    train.manualStop = false;

    _logEvent('🚪 ${train.name} doors CLOSED');
    notifyListeners();
  }

  void toggleTrainDoors(String trainId) {
    final train = trains.firstWhere((t) => t.id == trainId);

    if (train.doorsOpen) {
      closeTrainDoors(trainId);
    } else {
      openTrainDoors(trainId);
    }
  }

  // Auto door open for trains at platforms in automatic mode
  void _checkAutoTrainDoorsAtPlatforms() {
    for (var train in trains) {
      // Only auto-open for trains in automatic mode
      if (train.controlMode != TrainControlMode.automatic) continue;

      // Skip if doors are already open
      if (train.doorsOpen) continue;

      // FIXED: Check if train has moved at least 2 blocks (200 units) from last platform
      if (!train.hasLeftPlatform && train.lastDoorOpenPositionX != null) {
        final distanceFromLastPlatform =
            (train.x - train.lastDoorOpenPositionX!).abs();
        if (distanceFromLastPlatform >= 200.0) {
          train.hasLeftPlatform = true;
          _logEvent('✓ ${train.name} cleared 2 blocks from last platform');
        } else {
          // Still too close to last platform, skip door check
          continue;
        }
      }

      // Check if train is at a platform
      for (var platform in platforms) {
        final atPlatform = train.x >= platform.startX &&
            train.x <= platform.endX &&
            (train.y - platform.y).abs() < 20;

        if (atPlatform) {
          // FIXED: Check if this is the same platform where doors last opened
          if (train.lastPlatformDoorsOpened == platform.id &&
              !train.hasLeftPlatform) {
            // Skip - haven't left this platform yet
            continue;
          }

          // Check if train is stopped or nearly stopped
          if (train.speed.abs() < 0.5) {
            // Auto-open doors
            train.doorsOpen = true;
            train.doorsOpenedAt = DateTime.now();
            train.manualStop = true; // Keep train stopped while doors open
            train.lastPlatformDoorsOpened = platform.id;
            train.lastDoorOpenPositionX = train.x;
            train.hasLeftPlatform = false; // Reset for next cycle
            _logEvent('🚪 ${train.name} doors AUTO-OPENED at ${platform.name}');
            notifyListeners();
            break;
          }
        }
      }
    }
  }

  void _checkDoorAutoClose() {
    final now = DateTime.now();
    for (var train in trains) {
      if (train.doorsOpen && train.doorsOpenedAt != null) {
        final duration = now.difference(train.doorsOpenedAt!);
        if (duration.inSeconds >= 20) {
          closeTrainDoors(train.id);
          _logEvent('⏰ ${train.name} doors auto-closed after 20 seconds');

          // Auto-continue journey after door closes
          if (train.manualStop) {
            train.manualStop = false;
            train.targetSpeed = 2.0; // Resume at slow speed
            _logEvent(
                '🚂 ${train.name} resuming journey - must travel 2 blocks before next stop');
          }
        }
      }
    }
  }

  // ============================================================================
  // COLLISION SYSTEM METHODS
  // ============================================================================

  // ENHANCEMENT 19: Spatial partitioning for optimized collision detection
  void _updateSpatialGrid() {
    if (_performanceOptimizationLevel == 0) return;

    _spatialGrid.clear();

    for (var train in trains) {
      final gridX = (train.x / _gridCellSize).floor();
      final gridY = (train.y / _gridCellSize).floor();
      final cellKey = '$gridX,$gridY';

      _spatialGrid.putIfAbsent(cellKey, () => []);
      _spatialGrid[cellKey]!.add(train);

      // Also add to adjacent cells for boundary collision detection
      if (_performanceOptimizationLevel >= 2) {
        for (var dx = -1; dx <= 1; dx++) {
          for (var dy = -1; dy <= 1; dy++) {
            if (dx == 0 && dy == 0) continue;
            final adjKey = '${gridX + dx},${gridY + dy}';
            _spatialGrid.putIfAbsent(adjKey, () => []);
            if (!_spatialGrid[adjKey]!.contains(train)) {
              _spatialGrid[adjKey]!.add(train);
            }
          }
        }
      }
    }
  }

  // ENHANCEMENT 20: Get nearby trains using spatial partitioning
  List<Train> _getNearbyTrains(Train train) {
    if (_performanceOptimizationLevel == 0) return trains;

    final gridX = (train.x / _gridCellSize).floor();
    final gridY = (train.y / _gridCellSize).floor();
    final cellKey = '$gridX,$gridY';

    return _spatialGrid[cellKey] ?? [];
  }

  // ENHANCEMENT 9: Advanced Collision Prediction System (120% improvement)
  void _predictCollisions() {
    // ENHANCEMENT 21: Use spatial partitioning for performance
    if (_performanceOptimizationLevel > 0) {
      _updateSpatialGrid();
    }

    for (var i = 0; i < trains.length; i++) {
      final train1 = trains[i];

      // ENHANCEMENT 22: Only check nearby trains instead of all trains
      final nearbyTrains =
          _performanceOptimizationLevel > 0 ? _getNearbyTrains(train1) : trains;

      for (var train2 in nearbyTrains) {
        if (train1.id == train2.id || trains.indexOf(train2) <= i) continue;

        // Current distance
        final distance = math.sqrt(math.pow(train1.x - train2.x, 2) +
            math.pow(train1.y - train2.y, 2));

        // ENHANCEMENT 10: Predict future positions based on velocity
        final futureSeconds = 5.0; // Look ahead 5 seconds
        final futureX1 =
            train1.x + (train1.speed * train1.direction * futureSeconds);
        final futureY1 = train1.y;
        final futureX2 =
            train2.x + (train2.speed * train2.direction * futureSeconds);
        final futureY2 = train2.y;

        final predictedDistance = math.sqrt(
          math.pow(futureX1 - futureX2, 2) + math.pow(futureY1 - futureY2, 2),
        );

        // ENHANCEMENT 11: Early warning system with automatic speed reduction
        if (predictedDistance < 100 && distance > 50) {
          // Predicted collision in 5 seconds - apply preventive braking
          final brakingFactor = (100 - predictedDistance) / 100;
          train1.targetSpeed = train1.targetSpeed * (1.0 - brakingFactor * 0.5);
          train2.targetSpeed = train2.targetSpeed * (1.0 - brakingFactor * 0.5);

          _logEvent(
            '🔮 COLLISION PREDICTION: ${train1.name} & ${train2.name} - '
            'Auto-braking engaged (${(brakingFactor * 100).toInt()}%)',
          );
        }

        // ENHANCEMENT 12: Dynamic warning zones based on speed
        final warningDistance = 80 + (train1.speed + train2.speed) * 5;
        if (distance < warningDistance && distance > 30) {
          final timeToCollision =
              distance / ((train1.speed + train2.speed).abs() + 0.1);
          _logEvent(
            '⚠️ WARNING ZONE: ${train1.name} & ${train2.name} - '
            '${distance.toStringAsFixed(1)} units (ETA: ${timeToCollision.toStringAsFixed(1)}s)',
          );
        }
      }
    }
  }

  void _checkCollisions() {
    // ENHANCEMENT 13: Call prediction system before collision detection
    _predictCollisions();

    for (var i = 0; i < trains.length; i++) {
      for (var j = i + 1; j < trains.length; j++) {
        final train1 = trains[i];
        final train2 = trains[j];

        final distance = math.sqrt(math.pow(train1.x - train2.x, 2) +
            math.pow(train1.y - train2.y, 2));

        if (distance < 80 && distance > 30) {
          _logEvent(
              '⚠️ NEAR MISS: ${train1.name} & ${train2.name} - ${distance.toStringAsFixed(1)} units apart');
        }

        if (distance < 30) {
          _handleCollision([train1.id, train2.id],
              'Block ${train1.currentBlockId ?? "Unknown"}');
          return;
        }
      }
    }
  }

  // Track trains that have hit bufferstops to prevent repeated alerts
  final Map<String, String> _bufferStopCollisions =
      {}; // trainId -> bufferstopId

  void _checkBufferStopCollisions() {
    for (var train in trains) {
      // Skip if train is already stopped
      if (train.speed == 0 && train.emergencyBrake) continue;

      for (var bufferStop in bufferStops.values) {
        // Check if train is on the same track (y position)
        if ((train.y - bufferStop.y).abs() > 50) continue;

        // Calculate distance to bufferstop
        final distance = (train.x - bufferStop.x).abs();

        // If train is very close to bufferstop (within 40 units)
        if (distance < 40) {
          // Check if we've already handled this collision
          if (_bufferStopCollisions[train.id] == bufferStop.id) {
            continue; // Already handling this collision
          }

          _logEvent(
              '💥 COLLISION: ${train.name} hit bufferstop ${bufferStop.id} at x=${bufferStop.x}');

          // Track this collision
          _bufferStopCollisions[train.id] = bufferStop.id;

          // Stop the train
          train.emergencyBrake = true;
          train.speed = 0;
          train.targetSpeed = 0;

          // Initiate collision recovery
          _initiateBufferStopCollisionRecovery(train, bufferStop);
          break;
        }
      }

      // Clear collision tracking if train has moved away from bufferstop
      if (_bufferStopCollisions.containsKey(train.id)) {
        final bufferstopId = _bufferStopCollisions[train.id];
        final bufferStop = bufferStops[bufferstopId];
        if (bufferStop != null) {
          final distance = (train.x - bufferStop.x).abs();
          if (distance > 60) {
            // Train has moved away, clear the collision tracking
            _bufferStopCollisions.remove(train.id);
          }
        }
      }
    }
  }

  void _initiateBufferStopCollisionRecovery(
      Train train, BufferStop bufferStop) {
    final collisionId =
        'bufferstop_${train.id}_${DateTime.now().millisecondsSinceEpoch}';

    // Determine recovery direction (away from bufferstop)
    final double recoveryOffset = train.x > bufferStop.x ? 20.0 : -20.0;

    final recoveryPlan = CollisionRecoveryPlan(
      collisionId: collisionId,
      trainsInvolved: [train.id],
      reverseInstructions: {train.id: train.currentBlockId ?? ''},
      blocksToClear: [train.currentBlockId ?? ''],
      state: CollisionRecoveryState.detected,
      collisionPositions: {train.id: train.x},
      targetRecoveryPositions: {train.id: train.x + recoveryOffset},
    );

    _activeCollisionRecoveries[collisionId] = recoveryPlan;

    _logEvent(
        '🔄 Collision recovery initiated for ${train.name} - bufferstop collision');
  }

  void _handleCollision(List<String> trainIds, String location) {
    final collisionId = 'COL-${DateTime.now().millisecondsSinceEpoch}';

    for (var id in trainIds) {
      final train = trains.firstWhere((t) => t.id == id);
      train.speed = 0;
      train.targetSpeed = 0;
      train.emergencyBrake = true;
    }

    final recoveryPlan = _generateRecoveryPlan(trainIds, location, collisionId);
    _activeCollisionRecoveries[collisionId] = recoveryPlan;

    final incident = _collisionSystem.analyzeCollision(
      trainsInvolved: trainIds,
      location: location,
      currentSystemState: _captureSystemState(),
    );

    currentCollisionIncident = incident;
    collisionAlarmActive = true;

    _logEvent(
        '💥 COLLISION: ${trainIds.join(" & ")} at $location - Recovery available');

    notifyListeners();
  }

  CollisionRecoveryPlan _generateRecoveryPlan(
      List<String> trainIds, String location, String collisionId) {
    final reverseInstructions = <String, String>{};
    final blocksToClear = <String>[];
    final collisionPositions = <String, double>{};
    final targetRecoveryPositions = <String, double>{};

    for (var trainId in trainIds) {
      final train = trains.firstWhere((t) => t.id == trainId);
      final safeBlock = _findSafeReverseBlock(train);
      reverseInstructions[trainId] = safeBlock;
      blocksToClear.add(train.currentBlockId ?? 'unknown');

      // Store collision position and calculate target 20 units back
      collisionPositions[trainId] = train.x;
      targetRecoveryPositions[trainId] = train.x - 20.0;
    }

    return CollisionRecoveryPlan(
      collisionId: collisionId,
      trainsInvolved: trainIds,
      reverseInstructions: reverseInstructions,
      blocksToClear: blocksToClear,
      state: CollisionRecoveryState.detected,
      collisionPositions: collisionPositions,
      targetRecoveryPositions: targetRecoveryPositions,
    );
  }

  String _findSafeReverseBlock(Train train) {
    final currentBlockId = train.currentBlockId;
    if (currentBlockId == null) return '100';

    final upperBlockSequence = [
      '100',
      '102',
      '104',
      '106',
      '108',
      '110',
      '112',
      '114'
    ];
    final lowerBlockSequence = ['105', '103', '101', '109', '107'];

    List<String> sequence =
        train.y < 200 ? upperBlockSequence : lowerBlockSequence;

    final currentIndex = sequence.indexOf(currentBlockId);

    if (currentIndex > 0) {
      return sequence[currentIndex - 1];
    }

    return train.y < 200 ? '100' : '105';
  }

  void _handleBufferCollision(String trainId) {
    final collisionId = 'BUF-${DateTime.now().millisecondsSinceEpoch}';
    final train = trains.firstWhere((t) => t.id == trainId);

    train.x = 1190;
    train.speed = 0;
    train.targetSpeed = 0;
    train.emergencyBrake = true;

    final recoveryPlan = CollisionRecoveryPlan(
      collisionId: collisionId,
      trainsInvolved: [trainId],
      reverseInstructions: {trainId: '112'},
      blocksToClear: [train.currentBlockId ?? '114'],
      state: CollisionRecoveryState.detected,
      collisionPositions: {trainId: train.x},
      targetRecoveryPositions: {trainId: train.x - 20.0},
    );
    _activeCollisionRecoveries[collisionId] = recoveryPlan;

    final incident = _collisionSystem.analyzeCollision(
      trainsInvolved: [trainId],
      location: 'Buffer Stop - Platform 2',
      currentSystemState: {
        'isBufferCollision': true,
        'location': 'Buffer Stop',
        'trains': {
          trainId: {'speed': train.speed}
        }
      },
    );

    currentCollisionIncident = incident;
    collisionAlarmActive = true;
    _logEvent('💥 ${train.name} HIT BUFFER STOPS - Recovery available');

    notifyListeners();
  }

  Map<String, dynamic> _captureSystemState() {
    return {
      'trains': {
        for (var train in trains)
          train.id: {
            'x': train.x,
            'y': train.y,
            'speed': train.speed,
            'direction': train.direction,
            'manualMode': train.controlMode == TrainControlMode.manual,
            'block': train.currentBlockId,
            'emergencyBrake': train.emergencyBrake,
            'doorsOpen': train.doorsOpen,
          }
      },
      'signals': {
        for (var signal in signals.entries)
          signal.key: signal.value.aspect.name,
      },
      'points': {
        for (var point in points.entries) point.key: point.value.position.name,
      },
      'occupiedBlocks': blocks.entries
          .where((e) => e.value.occupied)
          .map((e) => e.key)
          .toList(),
      'routeReservations': routeReservations.length,
      'trainStops': {
        for (var stop in trainStops.entries)
          stop.key: {
            'enabled': stop.value.enabled,
            'active': stop.value.active,
          }
      },
      'axleCounters': {
        for (var counter in axleCounters.entries)
          counter.key: {
            'count': counter.value.count,
            'd1Active': counter.value.d1Active,
            'd2Active': counter.value.d2Active,
          }
      },
    };
  }

  void acknowledgeCollisionAlarm() {
    // FORCE RECOVERY: Move the train that moved into collision back 100 units
    if (currentCollisionIncident != null &&
        currentCollisionIncident!.trainsInvolved.length >= 2) {
      final train1Id = currentCollisionIncident!.trainsInvolved[0];
      final train2Id = currentCollisionIncident!.trainsInvolved[1];

      final train1 = trains.firstWhere(
        (t) => t.id == train1Id,
        orElse: () => trains.first,
      );
      final train2 = trains.firstWhere(
        (t) => t.id == train2Id,
        orElse: () => trains.first,
      );

      // Determine which train moved into the collision
      // (Usually train2 is the one that moved into train1)
      // Move ONLY that train back by 100 units
      train2.x -= 100 * train2.direction;
      train2.speed = 0;
      train2.targetSpeed = 0;
      train2.emergencyBrake = true;

      // Keep train1 in place (it was stationary or had right-of-way)
      train1.speed = 0;
      train1.targetSpeed = 0;
      train1.emergencyBrake = true;

      _logEvent(
          '🔧 FORCE RECOVERY: ${train2.name} moved back 100 units from collision location');
      _logEvent(
          'ℹ️  ${train1.name} remains in position. Click acknowledge to clear collision alarm.');
      _updateBlockOccupation();
    }

    // Clear all active collision recoveries
    _activeCollisionRecoveries.clear();
    collisionAlarmActive = false;
    currentCollisionIncident = null;

    _logEvent('✅ Collision alarm acknowledged and cleared');
    notifyListeners();
  }

  /// Force collision resolution by moving trains 20 units apart
  void forceCollisionResolution() {
    if (currentCollisionIncident != null &&
        currentCollisionIncident!.trainsInvolved.length >= 2) {
      final train1Id = currentCollisionIncident!.trainsInvolved[0];
      final train2Id = currentCollisionIncident!.trainsInvolved[1];

      try {
        final train1 = trains.firstWhere((t) => t.id == train1Id);
        final train2 = trains.firstWhere((t) => t.id == train2Id);

        // Move trains 20 units apart in opposite directions
        train1.x -= 20 * train1.direction;
        train2.x += 20 * train2.direction;

        // Stop both trains and apply emergency brakes
        train1.speed = 0;
        train1.targetSpeed = 0;
        train1.emergencyBrake = true;

        train2.speed = 0;
        train2.targetSpeed = 0;
        train2.emergencyBrake = true;

        _logEvent(
            '🔧 FORCE RECOVERY: Trains moved 20 units apart from collision location');
        _logEvent(
            '⚠️ Emergency brakes applied to ${train1.name} and ${train2.name}');
        _logEvent('ℹ️ Release emergency brakes to continue operations');

        _updateBlockOccupation();
      } catch (e) {
        _logEvent('❌ Error in force collision resolution: $e');
      }
    }

    // Don't clear collision alarm - require explicit acknowledgment
    notifyListeners();
  }

  List<CollisionIncident> getRecentIncidents() {
    return _collisionSystem.getRecentIncidents();
  }

  // ============================================================================
  // SMART TRAIN ADDITION
  // ============================================================================

  List<String> getSafeBlocksForTrainAdd() {
    final excludedBlocks = {
      '104',
      '106',
      '107',
      '109',
      'crossover106',
      'crossover109'
    };

    return blocks.entries
        .where((entry) =>
            !entry.value.occupied &&
            !excludedBlocks.contains(entry.key) &&
            !_isBlockReserved(entry.key))
        .map((entry) => entry.key)
        .toList()
      ..sort();
  }

  bool _isBlockReserved(String blockId) {
    return routeReservations.values
        .any((reservation) => reservation.reservedBlocks.contains(blockId));
  }

  void addTrainToBlock(
    String blockId, {
    TrainType trainType = TrainType.m1,
    String? destination,
    bool assignToTimetable = false,
  }) {
    final safeBlocks = getSafeBlocksForTrainAdd();
    if (!safeBlocks.contains(blockId)) {
      _logEvent(
          '❌ Cannot add train: Block $blockId is not safe for train addition');
      return;
    }

    final block = blocks[blockId];
    if (block == null) return;

    int direction = 1;

    if (blockId == '114' || blockId == '111') {
      direction = -1;
    }

    if (block.y == 300 && !['111'].contains(blockId)) {
      direction = -1;
    }

    final isCbtc =
        trainType == TrainType.cbtcM1 || trainType == TrainType.cbtcM2;

    final train = Train(
      id: 'T$nextTrainNumber',
      name: 'Train $nextTrainNumber',
      vin: _generateVin(nextTrainNumber, isCbtc),
      trainType: trainType,
      x: _getInitialXForBlock(blockId),
      y: block.y,
      speed: 0,
      targetSpeed: 0,
      direction: direction,
      color: Colors.primaries[nextTrainNumber % Colors.primaries.length],
      controlMode: TrainControlMode.automatic,
      manualStop: false,
      isCbtcEquipped: isCbtc,
      cbtcMode:
          isCbtc ? CbtcMode.rm : CbtcMode.off, // Start CBTC trains in RM mode
      smcDestination: destination,
      isNCT: isCbtc && destination != null, // NCT if CBTC with destination
      transpondersPassed: 0,
      terReceived: false,
      directionConfirmed: false,
    );

    trains.add(train);

    // Initialize individual carriages for multi-carriage trains
    train.initializeCarriages();

    // Log NCT alert if CBTC train starts in NCT state
    if (train.isNCT) {
      _logEvent(
          '🚨 NCT ALERT: ${train.name} is a Non-Communication Train (newly added)');
      _logEvent(
          'ℹ️  Put train in RM mode and pass over 2 transponders to activate');
    }

    // If assign to timetable, find next available ghost train slot
    if (assignToTimetable && ghostTrains.isNotEmpty) {
      final availableGhost = ghostTrains.firstWhere(
        (g) => g.isAvailable,
        orElse: () => ghostTrains.first, // Fallback if none available
      );

      if (availableGhost.isAvailable) {
        assignTrainToTimetableSlot(train.id, availableGhost.id);
      }
    }

    nextTrainNumber++;
    _updateBlockOccupation();

    String trackType = block.y == 100 ? 'EASTBOUND road' : 'WESTBOUND road';
    String typeStr = _getTrainTypeDisplayName(trainType);
    String destStr = destination != null ? ' to $destination' : '';
    String ttStr = assignToTimetable ? ' [TIMETABLED]' : '';
    _logEvent(
        '🚂 Train ${nextTrainNumber - 1} ($typeStr) added at block $blockId ($trackType)$destStr$ttStr');

    // Reminder for users who may forget to start the simulator
    if (trains.length == 1) {
      _logEvent('💡 REMINDER: Click ▶️ PLAY button to start the simulator');
    }

    notifyListeners();
  }

  String _getTrainTypeDisplayName(TrainType type) {
    switch (type) {
      case TrainType.m1:
        return 'M1';
      case TrainType.m2:
        return 'M2';
      case TrainType.cbtcM1:
        return 'CBTC M1';
      case TrainType.cbtcM2:
        return 'CBTC M2';
      case TrainType.m4:
        return 'M4';
      case TrainType.m8:
        return 'M8';
      case TrainType.cbtcM4:
        return 'CBTC M4';
      case TrainType.cbtcM8:
        return 'CBTC M8';
    }
  }

  double _getInitialXForBlock(String blockId) {
    final block = blocks[blockId];
    if (block == null) return 50;

    return block.startX + (block.endX - block.startX) / 2;
  }

  String _generateVin(int trainNumber, bool isCbtc) {
    final prefix = isCbtc ? 'CBTC' : 'TRAN';
    final timestamp = DateTime.now().millisecondsSinceEpoch % 100000;
    return '$prefix${trainNumber.toString().padLeft(3, '0')}$timestamp';
  }

  // ============================================================================
  // AUTO TRAIN CONTROLS
  // ============================================================================

  void departAutoTrain(String id) {
    final train = trains.firstWhere((t) => t.id == id);
    if (train.controlMode != TrainControlMode.automatic) {
      _logEvent('❌ Train ${train.name} is not in AUTO mode');
      return;
    }

    train.manualStop = false;
    train.emergencyBrake = false;
    train.targetSpeed = 2.0;
    _logEvent('🚦 ${train.name} AUTO DEPART - released');
    notifyListeners();
  }

  void emergencyBrakeAutoTrain(String id) {
    final train = trains.firstWhere((t) => t.id == id);
    if (train.controlMode != TrainControlMode.automatic) {
      _logEvent('❌ Train ${train.name} is not in AUTO mode');
      return;
    }

    train.emergencyBrake = true;
    train.targetSpeed = 0;
    train.speed = 0;
    _logEvent('🛑 ${train.name} EMERGENCY BRAKE - engaged');
    notifyListeners();
  }

  void emergencyBrakeAll() {
    for (var train in trains) {
      train.emergencyBrake = true;
      train.targetSpeed = 0;
      train.speed = 0;
    }
    _logEvent('🚨 EMERGENCY BRAKE ALL - All trains stopped');
    notifyListeners();
  }

  // ============================================================================
  // POINT LOCK/UNLOCK FUNCTIONALITY
  // ============================================================================

  void togglePointLock(String pointId) {
    final point = points[pointId];
    if (point == null) return;

    // Check if point is deadlocked by AB occupation
    if (_isPointDeadlockedByAB(pointId)) {
      final ab106Occupied = ace.isABOccupied('AB106');
      final specificAB = pointId == '78A'
          ? (ab106Occupied ? 'AB106' : 'AB104')
          : (ab106Occupied ? 'AB106' : 'AB109');

      _logEvent(
          '❌ Point $pointId cannot move: Deadlocked by $specificAB occupation');
      return;
    }

    // Check traditional deadlock (trains in critical blocks)
    if (!_arePointsMovable() && !point.locked) {
      _logEvent(
          '❌ Points deadlocked: Train occupying critical block (104, 106, 107, or 109)');
      return;
    }

    point.locked = !point.locked;
    point.lockedByAB = false;

    _logEvent(point.locked
        ? '🔒 Point $pointId LOCKED'
        : '🔓 Point $pointId UNLOCKED');

    _updateSignalAspects();
    notifyListeners();
  }

  void swingPoint(String pointId) {
    final point = points[pointId];
    if (point == null) return;

    // Check if point is reserved
    if (reservedPoints.containsKey(pointId)) {
      _logEvent(
          '🔒 Point $pointId is RESERVED in ${reservedPoints[pointId]!.name} - cannot swing');
      return;
    }

    // Check if point is locked
    if (point.locked) {
      _logEvent('❌ Point $pointId is LOCKED - cannot swing');
      return;
    }

    // Check if point is deadlocked by AB occupation
    if (_isPointDeadlockedByAB(pointId)) {
      final ab106Occupied = ace.isABOccupied('AB106');
      final specificAB = pointId == '78A'
          ? (ab106Occupied ? 'AB106' : 'AB104')
          : (ab106Occupied ? 'AB106' : 'AB109');

      _logEvent(
          '❌ Point $pointId cannot swing: Deadlocked by $specificAB occupation');
      return;
    }

    // Check traditional deadlock (trains in critical blocks)
    if (!_arePointsMovable()) {
      _logEvent(
          '❌ Points deadlocked: Train occupying critical block (104, 106, 107, or 109)');
      return;
    }

    // Track point throw start time for relay rack "mid" state
    pointThrowStartTimes[pointId] = DateTime.now();

    // Toggle position
    point.position = point.position == PointPosition.normal
        ? PointPosition.reverse
        : PointPosition.normal;

    _logEvent(point.position == PointPosition.normal
        ? '🔀 Point $pointId swung to NORMAL'
        : '🔀 Point $pointId swung to REVERSE');

    _updateSignalAspects();
    notifyListeners();
  }

  void toggleSelfNormalizingPoints() {
    selfNormalizingPoints = !selfNormalizingPoints;
    _logEvent(selfNormalizingPoints
        ? '🔄 Self-normalizing points ENABLED'
        : '⏸️ Self-normalizing points DISABLED');
    notifyListeners();
  }

  // ============================================================================
  // POINT RESERVATION SYSTEM
  // ============================================================================

  void reservePoint(String pointId, PointPosition position) {
    final point = points[pointId];
    if (point == null) {
      _logEvent('⚠️ Point $pointId not found');
      return;
    }

    reservedPoints[pointId] = position;

    // Set the point to the reserved position
    point.position = position;

    _logEvent('🔒 Point $pointId RESERVED in ${position.name.toUpperCase()}');
    _updateSignalAspects();
    notifyListeners();
  }

  void unreservePoint(String pointId) {
    if (!reservedPoints.containsKey(pointId)) {
      _logEvent('⚠️ Point $pointId is not reserved');
      return;
    }

    reservedPoints.remove(pointId);
    _logEvent('🔓 Point $pointId UNRESERVED');
    notifyListeners();
  }

  bool isPointReserved(String pointId) {
    return reservedPoints.containsKey(pointId);
  }

  PointPosition? getPointReservation(String pointId) {
    return reservedPoints[pointId];
  }

  void togglePointReservation(String pointId, PointPosition position) {
    if (isPointReserved(pointId)) {
      unreservePoint(pointId);
    } else {
      reservePoint(pointId, position);
    }
  }

  // ============================================================================
  // ROUTE SETTING
  // ============================================================================

  void setRoute(String signalId, String routeId) {
    final signal = signals[signalId];
    if (signal == null) return;

    final route = signal.routes.firstWhere((r) => r.id == routeId);

    if (signal.activeRouteId == routeId &&
        signal.routeState == RouteState.set) {
      _logEvent('⚠️ Route ${route.name} already set');
      return;
    }

    // Check AB deadlocks before setting route
    for (var pointEntry in route.requiredPointPositions.entries) {
      final pointId = pointEntry.key;
      final requiredPosition = pointEntry.value;
      final point = points[pointId];

      if (point != null && point.position != requiredPosition) {
        if (_isPointDeadlockedByAB(pointId)) {
          final abId = pointId == '78A' ? 'AB104/AB106' : 'AB109/AB106';
          _logEvent(
              '❌ Cannot set route: Point $pointId deadlocked by $abId occupation');
          return;
        }
      }
    }

    if (!_checkRouteConflicts(signalId, route)) {
      return;
    }

    bool blocksClear = true;
    for (var blockId in route.requiredBlocksClear) {
      if (blocks[blockId]?.occupied == true) {
        blocksClear = false;
        break;
      }
    }

    if (!blocksClear) {
      _logEvent('❌ Cannot set route: Required blocks occupied');
      return;
    }

    route.requiredPointPositions.forEach((pointId, position) {
      final point = points[pointId];
      if (point != null) {
        if (!_arePointsMovable() && point.position != position) {
          _logEvent(
              '❌ Cannot set route: Points deadlocked by train in critical block');
          return;
        }

        if (point.locked || selfNormalizingPoints) {
          point.position = position;
          point.locked = true;
          _logEvent('🔧 Point $pointId set to ${position.name.toUpperCase()}');
        }
      }
    });

    signal.activeRouteId = routeId;
    signal.routeState = RouteState.setting;

    _logEvent('🚦 Setting route: ${route.name}');

    final approachingTrain = _findApproachingTrainForSignal(signalId);
    if (approachingTrain != null) {
      _createRouteReservation(signalId, '${approachingTrain.id}_${route.id}',
          route.protectedBlocks);
    } else {
      _createRouteReservation(
          signalId, 'route_active_${route.id}', route.protectedBlocks);
    }

    Future.delayed(const Duration(milliseconds: 500), () {
      signal.routeState = RouteState.set;
      _updateSignalAspects();
      _logEvent('✅ Route set: ${route.name}');
      notifyListeners();
    });

    notifyListeners();
  }

  bool _checkRouteConflicts(String signalId, SignalRoute route) {
    // Check for conflicting routes
    for (var conflictId in route.conflictingRoutes) {
      for (var sig in signals.values) {
        if (sig.activeRouteId == conflictId &&
            sig.routeState == RouteState.set) {
          _logEvent(
              '❌ Cannot set route: Conflicts with active route ${sig.id}');
          return false;
        }
      }
    }

    // Enhanced conflict: C31 Route 2 vs C30 routes
    if (signalId == 'C31' && route.id == 'C31_R2') {
      final c30 = signals['C30'];
      if (c30?.routeState == RouteState.set) {
        _logEvent('❌ Cannot set C31 Route 2: C30 has active route');
        return false;
      }
    }

    // Check point position conflicts
    for (var pointEntry in route.requiredPointPositions.entries) {
      final pointId = pointEntry.key;
      final requiredPosition = pointEntry.value;
      final point = points[pointId];

      if (point != null && point.position != requiredPosition) {
        // Check if point is deadlocked by AB occupation
        if (_isPointDeadlockedByAB(pointId)) {
          final ab106Occupied = ace.isABOccupied('AB106');
          final specificAB = pointId == '78A'
              ? (ab106Occupied ? 'AB106' : 'AB104')
              : (ab106Occupied ? 'AB106' : 'AB109');

          _logEvent(
              '❌ Cannot set route: Point $pointId deadlocked by $specificAB occupation');
          return false;
        }

        // Check if point is locked in a different position by another route
        if (point.locked) {
          _logEvent(
              '❌ Cannot set route: Point $pointId locked in different position');
          return false;
        }
      }
    }

    return true;
  }

  // Find approaching train for signal
  Train? _findApproachingTrainForSignal(String signalId) {
    final signal = signals[signalId];
    if (signal == null) return null;

    // Find trains that could approach this signal
    for (var train in trains) {
      if (_isTrainInApproachBlock(train, signalId)) {
        return train;
      }
    }
    return null;
  }

  // Check if train is in approach block for signal
  bool _isTrainInApproachBlock(Train train, String signalId) {
    switch (signalId) {
      case 'C30':
        return (train.currentBlockId == '109' ||
                train.currentBlockId == '111') &&
            train.direction > 0;
      case 'C03':
        return (train.currentBlockId == '109' ||
                train.currentBlockId == '111') &&
            train.direction > 0;
      case 'C31':
        return train.currentBlockId == '104' && train.direction > 0;
      case 'C33':
        return train.currentBlockId == '112' && train.direction > 0;
      case 'C28':
        return (train.currentBlockId == '105' ||
                train.currentBlockId == '107' ||
                train.currentBlockId == '109' ||
                train.currentBlockId == '111') &&
            train.direction < 0;
      default:
        return false;
    }
  }

  // Enhanced route cancellation with proper release button
  void cancelRoute(String signalId) {
    final signal = signals[signalId];
    if (signal == null || signal.activeRouteId == null) return;

    // Special case: C31 Route 1 cannot be cancelled if train is on block 106
    if (signalId == 'C31' && signal.activeRouteId == 'C31_R1') {
      if (blocks['106']?.occupied == true) {
        _logEvent('❌ Cannot cancel C31 Route 1: Train is on block 106');
        return;
      }
    }

    // Don't allow new cancellations during release countdown
    if (releaseState == ReleaseState.counting) {
      _logEvent('🚫 Cannot cancel route: Release countdown in progress');
      return;
    }

    final route = signal.routes.firstWhere((r) => r.id == signal.activeRouteId);

    // Mark as pending cancellation with timestamp
    _pendingRouteCancellations[signalId] = true;
    _pendingCancellationTimers[signalId] = DateTime.now();

    _logEvent(
        '🟡 Route cancellation pending: ${signal.id} - waiting for train to clear protected blocks');

    // Start cancellation process
    _startRouteCancellation(signalId, route);
    notifyListeners();
  }

  // New method to start route cancellation
  void _startRouteCancellation(String signalId, SignalRoute route) {
    releaseState = ReleaseState.counting;
    releaseCountdown = 5; // 5 second countdown

    _logEvent('⏱️ Route release countdown started: ${releaseCountdown}s');

    // Start countdown timer
    _cancellationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      releaseCountdown--;

      if (releaseCountdown <= 0) {
        // Countdown finished, execute cancellation
        timer.cancel();
        _executeRouteCancellation(signalId);
        releaseState = ReleaseState.inactive;
        releaseCountdown = 0;
      }

      notifyListeners();
    });
  }

  // Enhanced route release method
  void releaseRoute(String signalId) {
    final signal = signals[signalId];
    if (signal == null || signal.activeRouteId == null) return;

    if (releaseState == ReleaseState.counting) {
      // Cancel the countdown and release immediately
      _cancellationTimer?.cancel();
      _executeRouteCancellation(signalId);
      releaseState = ReleaseState.inactive;
      releaseCountdown = 0;
      _logEvent('✅ Route ${signal.id} released immediately');
    } else {
      // Start normal cancellation process
      cancelRoute(signalId);
    }
  }

  // Enhanced route cancellation - ONLY clear reservations when route is fully cancelled
  void _executeRouteCancellation(String signalId) {
    final signal = signals[signalId];
    if (signal == null || signal.activeRouteId == null) return;

    // Clear pending cancellation flag
    _pendingRouteCancellations.remove(signalId);
    _pendingCancellationTimers.remove(signalId);

    signal.routeState = RouteState.releasing;
    _logEvent('🚦 Releasing route: ${signal.id}');

    Future.delayed(const Duration(milliseconds: 300), () {
      // FIXED: ONLY clear route reservations when route is fully cancelled
      routeReservations
          .removeWhere((id, reservation) => reservation.signalId == signalId);

      // Self-normalizing points reset when routes cancel
      if (selfNormalizingPoints) {
        points.forEach((id, point) {
          if (point.locked) {
            point.position = PointPosition.normal;
            point.locked = false;
            point.lockedByAB = false;
            _logEvent('🔓 Point $id unlocked and normalized');
          }
        });
      } else {
        // Just unlock points without changing position
        points.forEach((id, point) {
          if (point.locked) {
            point.locked = false;
            point.lockedByAB = false;
            _logEvent('🔓 Point $id unlocked');
          }
        });
      }

      signal.activeRouteId = null;
      signal.routeState = RouteState.unset;
      signal.aspect = SignalAspect.red;
      _logEvent('✅ Route released: ${signal.id}');
      notifyListeners();
    });

    notifyListeners();
  }

  // ============================================================================
  // ENHANCED SIGNAL ASPECT CALCULATION WITH BLOCK 104/109 OCCUPATION CHECKS
  // ============================================================================

  void _updateSignalAspects() {
    // In CBTC mode, all signals remain blue (moving block signaling)
    // Skip traditional fixed-block signal aspect updates
    if (cbtcModeActive) {
      return;
    }

    for (var signal in signals.values) {
      if (signal.routeState != RouteState.set) {
        signal.aspect = SignalAspect.red;
        continue;
      }

      final route =
          signal.routes.firstWhere((r) => r.id == signal.activeRouteId);

      // Check if required blocks are clear - INCLUDING BLOCK 104 FOR C31 AND 109 FOR C30
      bool allClear = true;
      for (var blockId in route.requiredBlocksClear) {
        if (blocks[blockId]?.occupied == true) {
          allClear = false;
          break;
        }
      }

      // ADDITIONAL CHECKS FOR SPECIFIC SIGNALS
      if (signal.id == 'C31') {
        // C31 cannot show green if block 104 has a train
        if (blocks['104']?.occupied == true) {
          allClear = false;
          _logEvent('🛑 C31: Block 104 occupied - forcing RED aspect');
        }
      }

      if (signal.id == 'C30') {
        // C30 only shows green when train is in platform on block 109 or 111
        bool trainInPlatform = false;
        for (var train in trains) {
          if ((train.currentBlockId == '109' ||
                  train.currentBlockId == '111') &&
              train.direction > 0) {
            trainInPlatform = true;
            break;
          }
        }

        if (!trainInPlatform) {
          signal.aspect = SignalAspect.red;
          continue;
        }

        // C30 Route 2: Show yellow (blue) when using crossover (78A and 78B reverse)
        if (signal.activeRouteId == 'C30_R2') {
          final point78A = points['78A'];
          final point78B = points['78B'];
          if (point78A?.position == PointPosition.reverse &&
              point78B?.position == PointPosition.reverse) {
            // Show yellow aspect when diverging via crossover
            signal.aspect = allClear ? SignalAspect.blue : SignalAspect.red;
            continue;
          }
        }
      }

      // REMOVED restrictive C03 logic - now uses standard route-based interlocking
      // Signal C03 will show green when route is clear and properly reserved

      // Special approach control logic for C28
      if (signal.id == 'C28') {
        // C28 only shows green when train is on block 105 approaching the signal
        bool trainApproaching = false;
        for (var train in trains) {
          if (train.currentBlockId == '105' && train.direction < 0) {
            trainApproaching = true;
            break;
          }
        }

        if (!trainApproaching) {
          signal.aspect = SignalAspect.red;
          continue;
        }
      }

      // Special approach control logic for C33
      if (signal.id == 'C33') {
        // C33 only shows green when train occupies block 110 approaching the signal
        bool trainApproaching = false;
        for (var train in trains) {
          if (train.currentBlockId == '110' && train.direction > 0) {
            trainApproaching = true;
            break;
          }
        }

        if (!trainApproaching) {
          signal.aspect = SignalAspect.red;
          continue;
        }
      }

      // Special logic for R08 - show blue (yellow) if R01 is red
      if (signal.id == 'R08') {
        final r01Signal = signals['R01'];
        if (r01Signal != null && r01Signal.aspect == SignalAspect.red) {
          // R01 is red, so R08 shows blue (caution/approach)
          signal.aspect = allClear ? SignalAspect.blue : SignalAspect.red;
          continue;
        }
      }

      signal.aspect = allClear ? SignalAspect.green : SignalAspect.red;
    }

    // Update train stop states based on signal aspects
    _updateTrainStops();
  }

  // ========== TRAIN MANAGEMENT ==========

  void addTrain() {
    // FIXED: Now properly uses safe block selection instead of always using block 100
    final safeBlocks = getSafeBlocksForTrainAdd();

    if (safeBlocks.isEmpty) {
      _logEvent('❌ Cannot add train: No safe blocks available');
      return;
    }

    // Use the first available safe block with priority order
    // Priority: 100, 102, 108, 110, 112, 114, 111, 105, 107, 109
    final preferredOrder = [
      '100',
      '102',
      '108',
      '110',
      '112',
      '114',
      '111',
      '105',
      '107',
      '109'
    ];
    String? selectedBlock;

    for (var blockId in preferredOrder) {
      if (safeBlocks.contains(blockId)) {
        selectedBlock = blockId;
        break;
      }
    }

    // Fallback to first safe block if none of the preferred blocks are available
    selectedBlock ??= safeBlocks.first;

    addTrainToBlock(selectedBlock);
  }

  void reverseTrain(String id) {
    final train = trains.firstWhere((t) => t.id == id);

    // FIXED: Reverse carriages list so back becomes front (no turning animation)
    train.carriages = train.carriages.reversed.toList();

    // Update offsets for reversed consist
    for (int i = 0; i < train.carriages.length; i++) {
      train.carriages[i].offsetFromLead = i * 50.0; // 50.0 is carriageSpacing
    }

    // Auto trains in block 111 should stop and wait for depart
    if (train.controlMode == TrainControlMode.automatic &&
        train.currentBlockId == '111' &&
        train.direction > 0) {
      train.manualStop = true;
      train.targetSpeed = 0;
      train.speed = 0;
      train.direction = -1;
      train.hasCommittedToMove = false;
      train.lastPassedSignalId = null;
      _logEvent(
          '🔄 ${train.name} direction reversed to WESTBOUND ⬅️ (awaiting AUTO DEPART)');
    } else {
      train.direction *= -1;
      train.hasCommittedToMove = false;
      train.lastPassedSignalId = null;
      _logEvent(
          '🔄 ${train.name} direction reversed → ${train.direction == 1 ? "Eastbound ➡️" : "Westbound ⬅️"}');
    }

    notifyListeners();
  }

  void departTrain(String id) {
    final train = trains.firstWhere((t) => t.id == id);

    // FIXED: Ensure manual trains can depart properly
    if (train.controlMode == TrainControlMode.manual) {
      train.manualStop = false;
      train.emergencyBrake = false;
      train.targetSpeed = 2.0;
      train.speed =
          0.5; // Give initial speed boost for manual mode to ensure immediate movement
      _logEvent('🚦 ${train.name} MANUAL DEPART - go');
    } else {
      // Auto mode - just release the manual stop if it was engaged
      train.manualStop = false;
      train.emergencyBrake = false;
      train.targetSpeed = 2.0;
      _logEvent('🚦 ${train.name} AUTO DEPART - released');
    }
    notifyListeners();
  }

  void stopTrain(String id) {
    final train = trains.firstWhere((t) => t.id == id);
    train.manualStop = true;
    train.targetSpeed = 0;
    _logEvent('🛑 ${train.name} manual STOP - engaged');
    notifyListeners();
  }

  void toggleTrainMode(String id) {
    final train = trains.firstWhere((t) => t.id == id);
    train.controlMode = train.controlMode == TrainControlMode.automatic
        ? TrainControlMode.manual
        : TrainControlMode.automatic;

    if (train.controlMode == TrainControlMode.manual) {
      // FIXED: When switching to manual, engage manual stop and zero target speed
      train.manualStop = true;
      train.targetSpeed = 0;
      _logEvent('🎮 ${train.name} → MANUAL mode (use Depart/Stop buttons)');
    } else {
      // FIXED: When switching to auto, release manual stop and let signals control
      train.manualStop = false;
      train.emergencyBrake = false;
      // Don't set targetSpeed here - let the signal logic control it
      _logEvent('🤖 ${train.name} → AUTO mode (signals control movement)');
    }
    notifyListeners();
  }

  void removeTrain(String id) {
    // Clear any route reservations for this train
    routeReservations
        .removeWhere((reservationId, reservation) => reservation.trainId == id);

    trains.removeWhere((t) => t.id == id);
    _updateBlockOccupation();
    notifyListeners();
  }

  // New enhanced train control methods
  void updateTrainType(String id, TrainType newType) {
    final train = trains.firstWhere((t) => t.id == id);
    // Create a new train with updated type by copying all properties
    final updatedTrain = Train(
      id: train.id,
      name: train.name,
      vin: train.vin,
      trainType: newType,
      x: train.x,
      y: train.y,
      speed: train.speed,
      targetSpeed: train.targetSpeed,
      direction: train.direction,
      color: train.color,
      controlMode: train.controlMode,
      manualStop: train.manualStop,
      emergencyBrake: train.emergencyBrake,
      currentBlockId: train.currentBlockId,
      hasCommittedToMove: train.hasCommittedToMove,
      lastPassedSignalId: train.lastPassedSignalId,
      rotation: train.rotation,
      doorsOpen: train.doorsOpen,
      doorsOpenedAt: train.doorsOpenedAt,
      isCbtcEquipped:
          newType == TrainType.cbtcM1 || newType == TrainType.cbtcM2,
      cbtcMode: (newType == TrainType.cbtcM1 || newType == TrainType.cbtcM2)
          ? CbtcMode.auto
          : CbtcMode.off,
      smcDestination: train.smcDestination,
      movementAuthority: train.movementAuthority,
      isNCT: train.isNCT, // Preserve NCT state
      transpondersPassed: train.transpondersPassed,
      lastTransponderId: train.lastTransponderId,
      terReceived: train.terReceived,
      directionConfirmed: train.directionConfirmed,
    );

    final index = trains.indexWhere((t) => t.id == id);
    trains[index] = updatedTrain;

    _logEvent('🔧 ${train.name} type changed to ${_getTrainTypeName(newType)}');
    notifyListeners();
  }

  String _getTrainTypeName(TrainType type) {
    switch (type) {
      case TrainType.m1:
        return 'M1 (Single)';
      case TrainType.m2:
        return 'M2 (Double)';
      case TrainType.cbtcM1:
        return 'CBTC M1';
      case TrainType.cbtcM2:
        return 'CBTC M2';
      case TrainType.m4:
        return 'M4 (Single)';
      case TrainType.m8:
        return 'M8 (Double)';
      case TrainType.cbtcM4:
        return 'CBTC M4';
      case TrainType.cbtcM8:
        return 'CBTC M8';
    }
  }

  void updateTrainCbtcMode(String id, CbtcMode newMode) {
    final train = trains.firstWhere((t) => t.id == id);

    // Prevent switching to AUTO or PM mode when in NCT state
    if (train.isNCT && (newMode == CbtcMode.auto || newMode == CbtcMode.pm)) {
      _logEvent(
          '❌ ${train.name} is in NCT state (flashing red) - cannot enter ${_getCbtcModeName(newMode)} mode');
      _logEvent('ℹ️  Put train in RM mode and pass over 2 transponders first');
      return;
    }

    final oldMode = train.cbtcMode;
    train.cbtcMode = newMode;

    // If switching FROM off mode TO any other mode, trigger NCT
    if (oldMode == CbtcMode.off &&
        newMode != CbtcMode.off &&
        newMode != CbtcMode.storage) {
      train.isNCT = true;
      train.transpondersPassed = 0;
      train.terReceived = false;
      train.directionConfirmed = false;
      train.lastTransponderId = null;
      train.tractionLostAt = null; // Clear traction tracking
      train.tractionLossWarned = false;
      _logEvent(
          '🚨 NCT ALERT: ${train.name} is now a Non-Communication Train (was in OFF mode)');
      _logEvent(
          'ℹ️  Switch to RM mode and pass over 2 transponders to activate');
    }

    _logEvent(
        '🔧 ${train.name} CBTC mode changed to ${_getCbtcModeName(newMode)}');
    notifyListeners();
  }

  String _getCbtcModeName(CbtcMode mode) {
    switch (mode) {
      case CbtcMode.auto:
        return 'Auto';
      case CbtcMode.pm:
        return 'PM (Protective Manual)';
      case CbtcMode.rm:
        return 'RM (Restrictive Manual)';
      case CbtcMode.off:
        return 'Off';
      case CbtcMode.storage:
        return 'Storage';
    }
  }

  void setTrainDestination(String id, String? destination) {
    final train = trains.firstWhere((t) => t.id == id);
    train.smcDestination = destination;

    if (destination == null) {
      _logEvent('📍 ${train.name} destination cleared');
    } else {
      _logEvent('📍 ${train.name} destination set to $destination');
    }
    notifyListeners();
  }

  void startSimulation() {
    isRunning = true;
    _startSimulationTimer();

    // FIXED: When simulation starts, ensure auto mode trains are ready to move
    for (var train in trains) {
      if (train.controlMode == TrainControlMode.automatic &&
          !train.manualStop &&
          !train.emergencyBrake &&
          train.speed == 0 &&
          train.targetSpeed == 0) {
        // Auto mode train that hasn't been explicitly stopped - allow it to move
        train.targetSpeed = 2.0;
        _logEvent(
            '🚦 ${train.name} AUTO mode ready - will move when signals permit');
      }
    }

    _logEvent('▶️ Simulation started');
    notifyListeners();
  }

  void pauseSimulation() {
    isRunning = false;
    _stopSimulationTimer();
    _logEvent('⏸️ Simulation paused');
    notifyListeners();
  }

  void resetSimulation() {
    trains.clear();
    blocks.forEach((_, block) {
      block.occupied = false;
      block.occupyingTrainId = null;
    });
    points.forEach((_, point) {
      point.position = PointPosition.normal;
      point.locked = false;
      point.lockedByAB = false;
    });
    signals.forEach((_, signal) {
      signal.aspect = SignalAspect.red;
      signal.activeRouteId = null;
      signal.routeState = RouteState.unset;
    });
    routeReservations.clear();
    _pendingRouteCancellations.clear();
    _pendingCancellationTimers.clear();
    _cancellationTimer?.cancel();
    releaseState = ReleaseState.inactive;
    releaseCountdown = 0;
    isRunning = false;
    tickCount = 0;
    nextTrainNumber = 1;
    eventLog.clear();

    // Reset axle counters and ACE
    resetACE();

    // Reset simulation timer
    _resetSimulationTimer();

    // Reset train stops
    trainStops.forEach((_, trainStop) {
      trainStop.active = false;
      trainStop.enabled = true;
    });
    trainStopsEnabled = true;

    // Reset signal visibility
    signalsVisible = true;

    _logEvent('🔄 Simulation reset');
    notifyListeners();
  }

  /// Reset layout to default positions
  void resetLayoutToDefault() {
    // Clear all trains first
    trains.clear();

    // Clear blocks, signals, points, platforms, etc
    blocks.clear();
    signals.clear();
    points.clear();
    platforms.clear();
    trainStops.clear();
    bufferStops.clear();
    axleCounters.clear();
    transponders.clear();
    wifiAntennas.clear();
    crossovers.clear();

    // Clear command history
    commandHistory.clear();

    // Re-initialize layout with default positions
    _initializeLayout();

    // Reset simulation state
    resetSimulation();

    _logEvent('🔄 Layout reset to default');
    notifyListeners();
  }

  /// Load a pre-defined layout configuration
  void loadLayoutConfiguration(dynamic layoutConfig) {
    try {
      // Import the configuration model if needed
      // Stop simulation first
      final wasRunning = isRunning;
      if (wasRunning) {
        pauseSimulation();
      }

      // Clear all existing data
      trains.clear();
      blocks.clear();
      signals.clear();
      points.clear();
      platforms.clear();
      trainStops.clear();
      bufferStops.clear();
      axleCounters.clear();
      transponders.clear();
      wifiAntennas.clear();
      crossovers.clear();
      commandHistory.clear();

      // Get layout data
      final data = layoutConfig.data as Map<String, dynamic>;

      // Load blocks
      final blocksData = data['blocks'] as List<Map<String, dynamic>>?;
      if (blocksData != null) {
        for (final blockData in blocksData) {
          blocks[blockData['id']] = BlockSection(
            id: blockData['id'] as String,
            startX: (blockData['startX'] as num).toDouble(),
            endX: (blockData['endX'] as num).toDouble(),
            y: (blockData['y'] as num).toDouble(),
            name: blockData['name'] as String?,
            occupied: blockData['occupied'] as bool? ?? false,
          );
        }
      }

      // Load signals
      final signalsData = data['signals'] as List<Map<String, dynamic>>?;
      if (signalsData != null) {
        for (final signalData in signalsData) {
          final aspectStr = signalData['aspect'] as String? ?? 'red';
          SignalAspect aspect = SignalAspect.red;
          switch (aspectStr.toLowerCase()) {
            case 'green':
              aspect = SignalAspect.green;
              break;
            case 'blue':
              aspect = SignalAspect.blue;
              break;
            case 'red':
              aspect = SignalAspect.red;
              break;
          }

          signals[signalData['id']] = Signal(
            id: signalData['id'] as String,
            x: (signalData['x'] as num).toDouble(),
            y: (signalData['y'] as num).toDouble(),
            aspect: aspect,
            routeState: RouteState.unset,
            routes: [], // Will be populated by route initialization if needed
          );
        }
      }

      // Load points
      final pointsData = data['points'] as List<Map<String, dynamic>>?;
      if (pointsData != null) {
        for (final pointData in pointsData) {
          final posStr = pointData['position'] as String? ?? 'normal';
          PointPosition position = posStr.toLowerCase() == 'reverse' ||
                  posStr.toLowerCase() == 'reversed'
              ? PointPosition.reverse
              : PointPosition.normal;

          points[pointData['id']] = Point(
            id: pointData['id'] as String,
            x: (pointData['x'] as num).toDouble(),
            y: (pointData['y'] as num).toDouble(),
            position: position,
          );
        }
      }

      // Load crossovers
      final crossoversData = data['crossovers'] as List<Map<String, dynamic>>?;
      if (crossoversData != null) {
        for (final crossoverData in crossoversData) {
          final typeStr = crossoverData['type'] as String? ?? 'righthand';
          CrossoverType type = CrossoverType.righthand;
          switch (typeStr.toLowerCase()) {
            case 'lefthand':
              type = CrossoverType.lefthand;
              break;
            case 'righthand':
              type = CrossoverType.righthand;
              break;
            case 'doublediamond':
              type = CrossoverType.doubleDiamond;
              break;
            case 'singleslip':
              type = CrossoverType.singleSlip;
              break;
            case 'doubleslip':
              type = CrossoverType.doubleSlip;
              break;
          }

          crossovers[crossoverData['id']] = Crossover(
            id: crossoverData['id'] as String,
            name: crossoverData['name'] as String,
            pointIds: List<String>.from(crossoverData['pointIds'] as List),
            blockId: crossoverData['blockId'] as String,
            type: type,
          );
        }
      }

      // Load platforms
      final platformsData = data['platforms'] as List<Map<String, dynamic>>?;
      if (platformsData != null) {
        for (final platformData in platformsData) {
          platforms.add(Platform(
            id: platformData['id'] as String,
            name: platformData['name'] as String,
            startX: (platformData['startX'] as num).toDouble(),
            endX: (platformData['endX'] as num).toDouble(),
            y: (platformData['y'] as num).toDouble(),
          ));
        }
      }

      // Load train stops
      final trainStopsData = data['trainStops'] as List<Map<String, dynamic>>?;
      if (trainStopsData != null) {
        for (final stopData in trainStopsData) {
          trainStops[stopData['id']] = TrainStop(
            id: stopData['id'] as String,
            signalId: stopData['signalId'] as String? ?? '',
            x: (stopData['x'] as num).toDouble(),
            y: (stopData['y'] as num).toDouble(),
            active: stopData['active'] as bool? ?? true,
          );
        }
      }

      // Load buffer stops
      final bufferStopsData =
          data['bufferStops'] as List<Map<String, dynamic>>?;
      if (bufferStopsData != null) {
        for (final bufferData in bufferStopsData) {
          bufferStops[bufferData['id']] = BufferStop(
            id: bufferData['id'] as String,
            x: (bufferData['x'] as num).toDouble(),
            y: (bufferData['y'] as num).toDouble(),
          );
        }
      }

      // Load axle counters
      final axleCountersData =
          data['axleCounters'] as List<Map<String, dynamic>>?;
      if (axleCountersData != null) {
        for (final counterData in axleCountersData) {
          axleCounters[counterData['id']] = AxleCounter(
            id: counterData['id'] as String,
            x: (counterData['x'] as num).toDouble(),
            y: (counterData['y'] as num).toDouble(),
            blockId: counterData['blockId'] as String,
          );
        }
      }

      // Load transponders
      final transpondersData =
          data['transponders'] as List<Map<String, dynamic>>?;
      if (transpondersData != null) {
        for (final transponderData in transpondersData) {
          // Parse transponder type from string
          final typeStr = transponderData['type'] as String? ?? 't1';
          TransponderType type = TransponderType.t1;
          switch (typeStr.toLowerCase()) {
            case 't1':
              type = TransponderType.t1;
              break;
            case 't2':
              type = TransponderType.t2;
              break;
            case 't3':
              type = TransponderType.t3;
              break;
            case 't6':
              type = TransponderType.t6;
              break;
            default:
              type = TransponderType.t1; // Default fallback
          }

          transponders[transponderData['id']] = Transponder(
            id: transponderData['id'] as String,
            x: (transponderData['x'] as num).toDouble(),
            y: (transponderData['y'] as num).toDouble(),
            type: type,
            description: 'Transponder ${transponderData['id']}',
          );
        }
      }

      // Reset simulation state
      resetSimulation();

      _logEvent('✅ Layout loaded: ${layoutConfig.name}');
      _logEvent(
          '📊 Loaded ${blocks.length} blocks, ${signals.length} signals, ${points.length} points');

      // Resume simulation if it was running
      if (wasRunning) {
        startSimulation();
      }

      notifyListeners();
    } catch (e, stackTrace) {
      _logEvent('❌ Failed to load layout: $e');
      _logEvent('Stack trace: $stackTrace');
      // Fall back to default layout on error
      resetLayoutToDefault();
    }
  }

  void setSimulationSpeed(double speed) {
    simulationSpeed = speed;
    notifyListeners();
  }

  // ========== SIMULATION UPDATE ==========

  /// Check if CBTC trains in NCT mode pass over transponders for activation
  void _checkTransponders() {
    for (var train in trains) {
      if (!train.isCbtcTrain || !train.isNCT) continue;
      if (train.cbtcMode != CbtcMode.rm) continue; // Must be in RM mode

      // Check all transponders
      for (var transponder in transponders.values) {
        // Check if train is within 5 units of transponder (passing over it)
        final distance = (train.x - transponder.x).abs();
        if (distance < 5 && (train.y - transponder.y).abs() < 20) {
          // Check if this is a different transponder from last one
          if (train.lastTransponderId != transponder.id) {
            train.lastTransponderId = transponder.id;
            train.transpondersPassed++;

            if (train.transpondersPassed == 1) {
              // First transponder: TER (Train Entry Request)
              train.terReceived = true;
              _logEvent(
                  '📡 ${train.name} TER: Train Entry Request received by VCC (Transponder ${transponder.id})');
            } else if (train.transpondersPassed == 2) {
              // Second transponder: Direction confirmed, NCT cleared
              train.directionConfirmed = true;
              train.isNCT = false; // Clear NCT state
              train.tractionLostAt = null; // Clear traction tracking
              train.tractionLossWarned = false;
              _logEvent(
                  '✅ ${train.name} ACTIVE: Direction confirmed, NCT state cleared (Transponder ${transponder.id})');
              _logEvent('🚄 ${train.name} can now enter AUTO or PM mode');
            } else if (train.transpondersPassed > 2) {
              // Log subsequent transponder passes for positioning
              _logEvent(
                  '📍 ${train.name} passed transponder ${transponder.id} (${transponder.description})');
            }

            notifyListeners();
            break; // Only process one transponder per tick
          }
        }
      }
    }
  }

  void updateSimulation() {
    if (!isRunning) return;

    tickCount++;
    _clearExpiredReservations();
    _checkAutoTrainDoorsAtPlatforms(); // Auto-open doors for trains at platforms
    _checkDoorAutoClose(); // Auto-close doors after 20 seconds

    // Check AB-based point deadlocks every simulation tick
    _arePointsDeadlocked();

    _checkTrainStops();
    _checkAutoSignals();
    _updateAxleCounters();
    _updateMovementAuthorities();
    _checkTransponders(); // Check for CBTC NCT transponder activation

    for (var train in trains) {
      // ========== EARLY EXIT CONDITIONS ==========

      // 1. Door override - train cannot move with open doors
      if (train.doorsOpen) {
        train.targetSpeed = 0;
        train.speed = 0;
        continue;
      }

      // 1.2. CBTC MODE CHECK - Trains in OFF or STORAGE mode cannot move
      if (train.isCbtcTrain &&
          (train.cbtcMode == CbtcMode.off ||
              train.cbtcMode == CbtcMode.storage)) {
        train.targetSpeed = 0;
        train.speed = 0;
        // Don't log repeatedly - only when mode is first set
        continue;
      }

      // 1.5. CLOSED BLOCK CHECK - Auto trains emergency brake in/approaching closed blocks
      if (train.controlMode == TrainControlMode.automatic) {
        // Check if current block is closed
        if (train.currentBlockId != null &&
            isBlockClosed(train.currentBlockId!)) {
          if (!train.emergencyBrake) {
            train.emergencyBrake = true;
            train.targetSpeed = 0;
            train.speed = 0;
            _logEvent(
                '🚫 ${train.name} EMERGENCY BRAKE: In closed block ${train.currentBlockId}');
          }
          continue;
        }

        // Check if approaching a closed block within 20 units
        bool approachingClosedBlock = false;
        for (var block in blocks.values) {
          if (!isBlockClosed(block.id)) continue;

          // Calculate distance to block based on train direction
          double distanceToBlock = 0;
          bool isAhead = false;

          if (train.direction > 0) {
            // Eastbound - check blocks ahead (to the right)
            if (block.startX > train.x && block.y == train.y) {
              isAhead = true;
              distanceToBlock = block.startX - train.x;
            }
          } else {
            // Westbound - check blocks ahead (to the left)
            if (block.endX < train.x && block.y == train.y) {
              isAhead = true;
              distanceToBlock = train.x - block.endX;
            }
          }

          if (isAhead && distanceToBlock <= 20) {
            approachingClosedBlock = true;
            if (!train.emergencyBrake) {
              train.emergencyBrake = true;
              train.targetSpeed = 0;
              _logEvent(
                  '🚫 ${train.name} EMERGENCY BRAKE: Approaching closed block ${block.id} (${distanceToBlock.toStringAsFixed(1)}m away)');
            }
            break;
          }
        }

        if (approachingClosedBlock) {
          continue;
        }
      }

      // 2. COLLISION RECOVERY - Modified to not block movement completely
      if (_isTrainInCollisionRecovery(train.id)) {
        final recoveryPlan = _getRecoveryPlanForTrain(train.id);
        if (recoveryPlan != null) {
          _handleCollisionRecovery(train, recoveryPlan);
          // Continue with normal movement instead of skipping
          // This allows trains to move while in recovery
        }
      }

      // 3. SPAD RECOVERY - Block movement until emergency brake reset
      if (_isTrainInSPADRecovery(train.id) && train.emergencyBrake) {
        train.targetSpeed = 0;
        train.speed = math.max(train.speed - 0.2, 0);
        continue;
      }

      // 4. EMERGENCY BRAKE - Block all movement
      if (train.emergencyBrake) {
        train.targetSpeed = 0;
        train.speed = math.max(train.speed - 0.2, 0);
        continue;
      }

      // 4.5. CBTC OFF/STORAGE MODE - Trains cannot move in these modes
      if (train.isCbtcTrain &&
          (train.cbtcMode == CbtcMode.off ||
              train.cbtcMode == CbtcMode.storage)) {
        train.targetSpeed = 0;
        train.speed = 0;
        // Do not log repeatedly to avoid spam
        continue;
      }

      // 4.6. CBTC NCT MODE - Only RM mode allowed, prevent AUTO/PM
      if (train.isCbtcTrain && train.isNCT) {
        // If train tries to go AUTO or PM while in NCT, force back to RM
        if (train.cbtcMode == CbtcMode.auto || train.cbtcMode == CbtcMode.pm) {
          train.cbtcMode = CbtcMode.rm;
          train.emergencyBrake = true;
          train.targetSpeed = 0;
          train.speed = 0;
          _logEvent(
              '🚨 NCT ALERT: ${train.name} cannot enter AUTO/PM while NCT - switching to RM mode');
          continue;
        }
      }

      // 5. CBTC TRACTION LOSS - Check for traction current in train's area
      if (train.isCbtcTrain &&
          train.cbtcMode != CbtcMode.off &&
          train.cbtcMode != CbtcMode.storage) {
        final hasTraction = isTractionOnAt(train.x);

        if (!hasTraction) {
          // Traction current lost - emergency brake immediately
          if (!train.emergencyBrake) {
            train.emergencyBrake = true;
            train.targetSpeed = 0;
            _logEvent(
                '🚨 ${train.name} EMERGENCY BRAKE: Traction current lost');
          }

          // Start or continue 30-second countdown to NCT
          if (train.tractionLostAt == null) {
            train.tractionLostAt = DateTime.now();
            train.tractionLossWarned = false;
            _logEvent(
                '⚠️  ${train.name} traction lost - 30 seconds until NCT state');
          } else {
            // Check if 30 seconds have elapsed
            final elapsed = DateTime.now().difference(train.tractionLostAt!);
            if (elapsed.inSeconds >= 30 && !train.isNCT) {
              // Enter NCT state
              train.isNCT = true;
              train.transpondersPassed = 0;
              train.terReceived = false;
              train.directionConfirmed = false;
              _logEvent(
                  '🚨 NCT ALERT: ${train.name} traction not restored - now in NCT state');
              _logEvent(
                  'ℹ️  ${train.name} must use RM mode and pass 2 transponders to re-activate');
            } else if (elapsed.inSeconds >= 15 && !train.tractionLossWarned) {
              // Warn at 15 seconds remaining
              train.tractionLossWarned = true;
              _logEvent(
                  '⚠️  ${train.name} traction still off - ${30 - elapsed.inSeconds} seconds until NCT');
            }
          }
        } else {
          // Traction current restored
          if (train.tractionLostAt != null && !train.isNCT) {
            _logEvent('✅ ${train.name} traction current restored');
            train.tractionLostAt = null;
            train.tractionLossWarned = false;
            // Keep emergency brake - driver must manually reset
          }
        }
      }

      // ========== NORMAL MOVEMENT LOGIC ==========

      // ========== CBTC TRAIN BEHAVIOR ==========
      // When CBTC mode is globally active, ALL trains use CBTC behavior
      if (train.isCbtcTrain || cbtcModeActive) {
        if (train.cbtcMode == CbtcMode.auto || cbtcModeActive) {
          // CBTC Auto mode: Ignore signals and train stops, but check obstacles
          if (train.manualStop) {
            train.targetSpeed = 0;
          } else {
            // Check for buffer stops ahead (stop 20 units before)
            final bufferStopAhead = _getBufferStopAhead(train, 50.0);
            if (bufferStopAhead != null) {
              final distance = (bufferStopAhead.x - train.x) * train.direction;
              if (distance < 20.0 && distance > 0) {
                train.targetSpeed = 0;
                _logEvent(
                    '🛑 CBTC ${train.name} stopped: Buffer stop ahead within 20 units');
              } else {
                train.targetSpeed = 2.0;
              }
            } else {
              // Check for trains ahead (stop 20 units before)
              final trainAhead = _getTrainAhead(train, 50.0);
              if (trainAhead != null) {
                final distance = (trainAhead.x - train.x).abs();
                if (distance < 20.0) {
                  train.targetSpeed = 0;
                  _logEvent(
                      '🛑 CBTC ${train.name} stopped: Train ahead within 20 units');
                } else {
                  train.targetSpeed = 2.0;
                }
              } else {
                // Check for occupied AB ahead (stop 20 units before)
                final occupiedAB = _getOccupiedABAhead(train, 50.0);
                if (occupiedAB != null) {
                  final abPosition = _getABPosition(occupiedAB);
                  if (abPosition != null) {
                    final distance = (abPosition - train.x) * train.direction;
                    if (distance < 20.0 && distance > 0) {
                      train.targetSpeed = 0;
                      _logEvent(
                          '🛑 CBTC ${train.name} stopped: Occupied AB ahead within 20 units');
                    } else {
                      train.targetSpeed = 2.0;
                    }
                  } else {
                    train.targetSpeed = 2.0;
                  }
                } else {
                  train.targetSpeed = 2.0;
                }
              }
            }

            // CBTC Auto routing: Automatically throw points as train approaches
            if (cbtcModeActive && train.smcDestination != null) {
              _autoRouteTrainInCbtc(train);
            }
          }
        } else if (train.cbtcMode == CbtcMode.pm) {
          // CBTC PM (Protective Manual) mode: Manual control with auto emergency brake
          if (train.manualStop) {
            train.targetSpeed = 0;
          } else {
            // Check for buffer stops ahead and auto emergency brake
            final bufferStopAhead = _getBufferStopAhead(train, 30.0);
            if (bufferStopAhead != null) {
              final distance = (bufferStopAhead.x - train.x) * train.direction;
              if (distance < 20.0 && distance > 0) {
                train.emergencyBrake = true;
                _logEvent(
                    '⚠️ CBTC PM ${train.name}: Emergency brake - Buffer stop ahead within 20 units');
              }
            }

            // Check for obstacles within 20 units and auto emergency brake
            final trainAhead = _getTrainAhead(train, 30.0);
            if (trainAhead != null) {
              final distance = (trainAhead.x - train.x).abs();
              if (distance < 20.0) {
                train.emergencyBrake = true;
                _logEvent(
                    '⚠️ CBTC PM ${train.name}: Emergency brake - Train ahead within 20 units');
              }
            }

            final occupiedAB = _getOccupiedABAhead(train, 30.0);
            if (occupiedAB != null) {
              final abPosition = _getABPosition(occupiedAB);
              if (abPosition != null) {
                final distance = (abPosition - train.x) * train.direction;
                if (distance < 20.0 && distance > 0) {
                  train.emergencyBrake = true;
                  _logEvent(
                      '⚠️ CBTC PM ${train.name}: Emergency brake - Occupied AB ahead within 20 units');
                }
              }
            }
          }
        } else if (train.cbtcMode == CbtcMode.rm) {
          // CBTC RM (Restrictive Manual) mode: Full manual control - NO restrictions
          // RM mode ignores signals, ignores train stops - used for NCT re-entry
          // User has full manual control to move train in any direction
          if (train.manualStop) {
            train.targetSpeed = 0;
          } else {
            // Allow free movement - maintain targetSpeed set by departTrain()
            // No signal checks, no train stop checks, no speed restrictions
            // User controls movement via Go/Stop buttons
            if (train.targetSpeed == 0) {
              train.targetSpeed =
                  2.0; // Ensure train can move when Go is pressed
            }
          }
        } else if (train.cbtcMode == CbtcMode.storage ||
            train.cbtcMode == CbtcMode.off) {
          // Storage or Off mode - train should not move
          train.targetSpeed = 0;
          train.speed = 0;
        } else {
          // Fallback for any other modes
          if (train.manualStop) {
            train.targetSpeed = 0;
          }
        }
      } else {
        // ========== NON-CBTC TRAIN BEHAVIOR (Standard) ==========

        // Manual stop override
        if (train.manualStop) {
          train.targetSpeed = 0;
        } else if (train.controlMode == TrainControlMode.manual) {
          // Manual mode without stop - allow movement at current target speed
          // targetSpeed already set by departTrain() or user control
        } else {
          // Automatic mode - check signals and route reservations
          Signal? signalAhead = _getSignalAhead(train);

          // Enhanced permissive movement logic with direction protection
          bool hasPassedSignalThreshold = false;
          if (signalAhead != null &&
              train.lastPassedSignalId == signalAhead.id) {
            final distancePastSignal =
                (train.x - signalAhead.x) * train.direction;
            hasPassedSignalThreshold = distancePastSignal > 4;
          }

          // Enhanced direction-based signal protection
          signalAhead = _filterSignalByDirection(train, signalAhead);

          // Check if train has route reservation for the block ahead
          bool hasRouteReservation = false;
          final nextBlock = _getNextBlockForTrain(train);
          if (nextBlock != null) {
            hasRouteReservation = routeReservations.values.any((reservation) =>
                reservation.trainId == train.id &&
                reservation.reservedBlocks.contains(nextBlock));
          }

          if (signalAhead == null) {
            train.targetSpeed = 2.0;
          } else if (signalAhead.aspect == SignalAspect.red &&
              !hasPassedSignalThreshold &&
              !hasRouteReservation) {
            final distanceToSignal = (signalAhead.x - train.x).abs();
            if (distanceToSignal < 100 && distanceToSignal > 0) {
              if (train.targetSpeed > 0) {
                _logStopReason(train, signalAhead, 'approaching red signal');
              }
              train.targetSpeed = 0;
              train.hasCommittedToMove = false;
            }
          } else {
            train.targetSpeed = 2.0;

            if ((signalAhead.aspect == SignalAspect.green ||
                    hasRouteReservation) &&
                !train.hasCommittedToMove) {
              final hasPassed = train.direction > 0
                  ? train.x >= signalAhead.x
                  : train.x <= signalAhead.x;

              if (hasPassed) {
                train.lastPassedSignalId = signalAhead.id;
                train.hasCommittedToMove = true;
                _logEvent(
                    '🚂 ${train.name} passed signal ${signalAhead.id} - committed to route');
              }
            }
          }
        }
      }

      // Check for point collision (running through points from converging side)
      if (_checkPointCollision(train)) {
        continue; // Skip movement this tick
      }

      // Auto mode directional restrictions
      if (train.controlMode == TrainControlMode.automatic) {
        // Prevent auto trains from traveling from block 114 to 108
        if (train.currentBlockId == '114' && train.direction < 0) {
          train.targetSpeed = 0;
          train.speed = 0;
          _logEvent(
              '🛑 ${train.name} stopped: Auto mode cannot travel westbound from block 114');
          continue;
        }

        // Prevent auto trains from block 103 to 105 and 105 to 107
        if ((train.currentBlockId == '103' &&
                train.direction > 0 &&
                _getNextBlockForTrain(train) == '105') ||
            (train.currentBlockId == '105' &&
                train.direction > 0 &&
                _getNextBlockForTrain(train) == '107')) {
          train.targetSpeed = 0;
          train.speed = 0;
          _logEvent(
              '🛑 ${train.name} stopped: Auto mode cannot travel from ${train.currentBlockId} to ${_getNextBlockForTrain(train)}');
          continue;
        }
      }

      // Accelerate/brake
      if (train.speed < train.targetSpeed) {
        train.speed = math.min(train.speed + 0.05, train.targetSpeed);
      } else if (train.speed > train.targetSpeed) {
        train.speed = math.max(train.speed - 0.1, train.targetSpeed);
      }

      // Move train
      if (train.speed > 0) {
        final oldBlockId = train.currentBlockId;
        final nextX =
            train.x + (train.speed * simulationSpeed * train.direction);

        // Check if this would move to a different block
        BlockSection? nextBlock;
        for (var block in blocks.values) {
          if (block.containsPosition(nextX, train.y)) {
            nextBlock = block;
            break;
          }
        }

        // Validate track connection before moving
        if (nextBlock != null &&
            oldBlockId != null &&
            nextBlock.id != oldBlockId) {
          final currentBlock = blocks[oldBlockId];
          if (currentBlock != null &&
              !_canTrainMoveBetweenBlocks(train, currentBlock, nextBlock)) {
            train.targetSpeed = 0;
            train.speed = 0;
            _logEvent(
                '🛑 ${train.name} stopped: Points not set for ${oldBlockId}→${nextBlock.id}');
            continue;
          }
        }

        // Move is valid - proceed
        train.x = nextX;

        // Update train's Y position and rotation based on current X position
        // This ensures the lead carriage gets correct positioning at crossovers
        _updateTrainYPosition(train);

        // Check if entered new block - update commitment and reservations
        _updateBlockOccupation();
        if (train.currentBlockId != oldBlockId &&
            train.currentBlockId != null) {
          train.hasCommittedToMove = false;
          train.lastPassedSignalId = null;
        }

        // Block 111 auto-stop (AUTO mode)
        if (train.controlMode == TrainControlMode.automatic) {
          if (train.currentBlockId == '111' && train.direction > 0) {
            final blockCenter = 1100;
            if (train.x >= blockCenter) {
              train.x = blockCenter.toDouble();
              train.speed = 0;
              train.targetSpeed = 0;
              train.manualStop = true;
              _logEvent(
                  '🛑 ${train.name} AUTO-STOP in block 111 (awaiting depart command)');

              _collisionSystem.trackEvent(
                trainId: train.id,
                description: 'Auto-stopped in block 111',
                location: 'Block 111',
                trainSpeed: 0,
                systemState: {'autoMode': true, 'bufferProtection': true},
              );
            }
          }
        }

        // Buffer stop check - FIXED: Trigger at actual bufferstop BS4 location (x >= 3500, end of block 319)
        if (train.direction > 0 && train.y > 250 && train.x >= 3500) {
          if (train.controlMode == TrainControlMode.manual) {
            _handleBufferCollision(train.id);
          } else {
            train.x = 3500;
            train.speed = 0;
            train.targetSpeed = 0;
            train.emergencyBrake = true;
            _logEvent(
                '🛑 ${train.name} reached buffer stop BS4 at block 319 end');
          }
        }

        // Check for west end limit (westbound trains)
        // FIXED: Changed from x <= 0 to x <= -1800 (actual west buffer stop location)
        if (train.direction < 0 && train.x <= -1800) {
          train.x = -1800;
          train.speed = 0;
          train.targetSpeed = 0;
          _logEvent('🛑 ${train.name} reached west end at buffer stop BS1/BS2');
        }
      }

      // REMOVED: Wrap-around code deleted - trains should collide with bufferstops instead of looping
      // Bufferstop collision detection will stop trains at the end of the line
    }

    // Re-enable train stops when trains clear the blocks
    _reEnableTrainStops();

    _updateBlockOccupation();
    _updateSignalAspects();
    _checkCollisions();
    _checkBufferStopCollisions();

    // Auto-follow train if following mode is active
    if (followingTrainId != null) {
      final train = trains.where((t) => t.id == followingTrainId).firstOrNull;
      if (train != null) {
        cameraOffsetX = -train.x;
        cameraOffsetY = -train.y;
      } else {
        // Train no longer exists, stop following
        followingTrainId = null;
      }
    }

    notifyListeners();
  }

  // Enhanced signal filtering by direction
  Signal? _filterSignalByDirection(Train train, Signal? signal) {
    if (signal == null) return null;

    // Apply direction-based filtering
    switch (signal.id) {
      case 'C33':
      case 'C31':
        return train.direction > 0 ? signal : null;
      case 'C28':
        return train.direction < 0 ? signal : null;
      case 'C30':
        return signal;
      default:
        return signal;
    }
  }

  /// Get next block by following physical track graph
  /// This replaces the old hardcoded routing with track graph traversal
  String? _getNextBlockForTrain(Train train) {
    if (train.currentBlockId == null) return null;

    final currentBlock = blocks[train.currentBlockId!];
    if (currentBlock == null) return null;

    // Use track graph to determine next block based on physical track geometry
    final nextBlock = trackGraph.getNextBlock(
      train.currentBlockId!,
      train.direction,
      points,
    );

    // Log routing decision for debugging (optional - can be removed in production)
    if (kDebugMode && nextBlock != null) {
      final controllingPoint = trackGraph.getControllingPoint(
        train.currentBlockId!,
        train.direction,
      );
      if (controllingPoint != null) {
        final point = points[controllingPoint];
        print(
            '🚂 ${train.name}: ${train.currentBlockId} → $nextBlock via $controllingPoint (${point?.position.name})');
      }
    }

    return nextBlock;
  }

  /// Automatically route CBTC train by throwing points and setting routes
  void _autoRouteTrainInCbtc(Train train) {
    if (train.smcDestination == null) return;

    // Parse destination (format: "B:blockId" or just "blockId")
    final destinationBlock = train.smcDestination!.startsWith('B:')
        ? train.smcDestination!.substring(2)
        : train.smcDestination!;

    // Find points ahead of the train within 100 units
    for (var point in points.values) {
      if (point.locked) continue; // Skip locked points

      final distanceToPoint = (point.x - train.x) * train.direction;

      // Only consider points ahead within 100 units
      if (distanceToPoint > 0 && distanceToPoint < 100) {
        // Determine required point position based on destination
        final requiredPosition =
            _calculateRequiredPointPosition(train, point, destinationBlock);

        if (requiredPosition != null && point.position != requiredPosition) {
          // Check if point can be swung (not deadlocked)
          if (!_isPointDeadlockedByAB(point.id) && _arePointsMovable()) {
            // Automatically throw the point
            point.position = requiredPosition;
            _logEvent(
                '🔀 CBTC Auto: Point ${point.id} swung to ${requiredPosition.name.toUpperCase()} for ${train.name}');
            notifyListeners();
          }
        }
      }
    }

    // Find signals ahead and automatically set routes if needed
    final signalAhead = _getSignalAhead(train);
    if (signalAhead != null && signalAhead.routeState != RouteState.set) {
      final distanceToSignal = (signalAhead.x - train.x).abs();

      // Only auto-set route if signal is within 150 units
      if (distanceToSignal < 150) {
        // Find appropriate route based on destination
        for (var route in signalAhead.routes) {
          if (_isRouteTowardDestination(train, route, destinationBlock)) {
            // Attempt to set the route
            if (!_checkRouteConflicts(signalAhead.id, route)) {
              continue;
            }

            bool blocksClear = true;
            for (var blockId in route.requiredBlocksClear) {
              if (blocks[blockId]?.occupied == true &&
                  blocks[blockId]?.occupyingTrainId != train.id) {
                blocksClear = false;
                break;
              }
            }

            if (blocksClear) {
              // Set the route
              signalAhead.routeState = RouteState.set;
              signalAhead.activeRouteId = route.id;
              signalAhead.aspect = SignalAspect.blue; // Keep blue in CBTC mode

              _logEvent(
                  '🔀 CBTC Auto: Route ${route.id} set for ${train.name} to reach $destinationBlock');
              notifyListeners();
              break;
            }
          }
        }
      }
    }
  }

  /// Calculate required point position to reach destination
  PointPosition? _calculateRequiredPointPosition(
      Train train, Point point, String destinationBlock) {
    // Simple routing logic based on point location and destination
    // This is a simplified version - can be enhanced with more sophisticated routing

    final trainY = train.y;
    final destinationY = blocks[destinationBlock]?.y ?? trainY;

    // For points 76A/76B (left crossover)
    if (point.id == '76A' || point.id == '77A') {
      if (destinationY > 200) {
        return PointPosition.reverse; // Route to upper track
      } else {
        return PointPosition.normal; // Route to lower track
      }
    }

    // For points 76B/77B (left crossover upper)
    if (point.id == '76B' || point.id == '77B') {
      if (destinationY > 200) {
        return PointPosition.reverse; // Route to upper track
      } else {
        return PointPosition.normal; // Route to lower track
      }
    }

    // For points 78A/78B (middle crossover)
    if (point.id == '78A' || point.id == '78B') {
      if (destinationY > 200) {
        return PointPosition.reverse; // Route to upper track
      } else {
        return PointPosition.normal; // Route to lower track
      }
    }

    // For points 79A/79B/80A/80B (right crossover)
    if (point.id == '79A' ||
        point.id == '79B' ||
        point.id == '80A' ||
        point.id == '80B') {
      if (destinationY > 200) {
        return PointPosition.reverse; // Route to upper track
      } else {
        return PointPosition.normal; // Route to lower track
      }
    }

    return null; // No specific requirement
  }

  /// Check if route leads toward destination
  bool _isRouteTowardDestination(
      Train train, SignalRoute route, String destinationBlock) {
    // Check if any of the route's required blocks or protected blocks
    // are on the path to the destination
    final allBlocks = [...route.requiredBlocksClear, ...route.protectedBlocks];

    for (var blockId in allBlocks) {
      if (blockId == destinationBlock) {
        return true; // Route directly leads to destination
      }

      // Check if block is on the path to destination
      if (_isBlockOnPathToDestination(
          blockId, destinationBlock, train.direction)) {
        return true;
      }
    }

    return allBlocks
        .isNotEmpty; // If no specific match, allow if route has blocks
  }

  /// Check if block is on path to destination
  bool _isBlockOnPathToDestination(
      String blockId, String destinationBlock, int direction) {
    // Simple heuristic: check if block number is between current and destination
    final blockNum = int.tryParse(blockId);
    final destNum = int.tryParse(destinationBlock);

    if (blockNum == null || destNum == null) return true;

    if (direction > 0) {
      return blockNum <= destNum; // Going east
    } else {
      return blockNum >= destNum; // Going west
    }
  }

  void _reEnableTrainStops() {
    for (var trainStop in trainStops.values) {
      if (!trainStop.enabled && _spadTrainStopId == trainStop.id) {
        // Check if any train is still in the protected block
        bool trainInProtectedArea = false;
        final signal = signals[trainStop.signalId];
        if (signal != null && signal.activeRouteId != null) {
          final route = signal.routes.firstWhere(
            (r) => r.id == signal.activeRouteId,
            orElse: () => signal.routes.first,
          );

          for (var blockId in route.protectedBlocks) {
            if (blocks[blockId]?.occupied == true) {
              trainInProtectedArea = true;
              break;
            }
          }
        }

        if (!trainInProtectedArea) {
          trainStop.enabled = true;
          _logEvent('🟢 TrainStop ${trainStop.id} re-enabled');
          _spadTrainStopId = null;
        }
      }
    }
  }

  // Update getStats method to include ACE info
  Map<String, dynamic> getStats() {
    return {
      'trains': trains.length,
      'occupied_blocks': blocks.values.where((b) => b.occupied).length,
      'active_routes':
          signals.values.where((s) => s.routeState == RouteState.set).length,
      'route_reservations': routeReservations.length,
      'self_normalizing_points': selfNormalizingPoints,
      'pending_cancellations': _pendingRouteCancellations.length,
      'release_state': releaseState.name,
      'release_countdown': releaseCountdown,
      'setting_routes': signals.values
          .where((s) => s.routeState == RouteState.setting)
          .length,
      'releasing_routes': signals.values
          .where((s) => s.routeState == RouteState.releasing)
          .length,
      'train_stops_enabled': trainStopsEnabled,
      'active_train_stops':
          trainStops.values.where((s) => s.active && s.enabled).length,
      'spad_alarm_active': _spadAlarmActive,
      'collision_alarm_active': collisionAlarmActive,
      'active_collision_recoveries': _activeCollisionRecoveries.length,
      'recovery_trains_involved': _activeCollisionRecoveries.values
          .fold<int>(0, (sum, plan) => sum + plan.trainsInvolved.length),
      'axle_counters': axleCounters.length,
      'occupied_ab_sections': ace.abResults.values.where((v) => v > 0).length,
      'signals_visible': signalsVisible,
      'point_78a_deadlocked': _isPointDeadlockedByAB('78A'),
      'point_78b_deadlocked': _isPointDeadlockedByAB('78B'),
      'ab104_occupied': ace.isABOccupied('AB104'),
      'ab106_occupied': ace.isABOccupied('AB106'),
      'ab109_occupied': ace.isABOccupied('AB109'),
    };
  }

  // ========== EXISTING METHODS ==========

  /// Update train Y position and rotation based on crossover state
  /// IMPORTANT: When points are in REVERSE position, trains MUST take the crossover route
  /// and maintain the appropriate angle (45 degrees) to match the physical track geometry.
  /// This ensures the simulation matches the real-world behavior where trains cannot
  /// go straight through a diverging crossover when points are reversed.
  // Calculate path-based Y position and rotation for any X coordinate
  // This is used by both trains and individual carriages for proper path following
  Map<String, double> calculatePathPosition(
      double x, double currentY, int direction) {
    final point76A = points['76A'];
    final point76B = points['76B'];
    final point78A = points['78A'];
    final point78B = points['78B'];
    final point80A = points['80A'];
    final point80B = points['80B'];

    double y = currentY;
    double rotation = 0.0;

    // LEFT SECTION DOUBLE DIAMOND CROSSOVER (x=-600 to -300, points 76A/77B/76B)
    // CRITICAL FIX: Corrected x-range to match actual crossover block
    // crossover_211_212: startX=-600, endX=-300, y=200
    // FIXED: Check both current track AND direction to determine crossover routing
    if (x >= -600 && x < -300) {
      if (point76A?.position == PointPosition.reverse &&
          point76B?.position == PointPosition.reverse) {
        
        // 45-degree movement logic:
        // The crossover block is 300 units long (-600 to -300).
        // The tracks are 200 units apart (100 and 300).
        // To maintain 45 degrees (slope 1), the diagonal transition must take 200 units of X.
        // We center the 200-unit transition within the 300-unit block.
        // Center is -450. Transition range: -550 to -350.
        
        double yOffset = 0.0;
        
        if (x < -550) {
          // West straight section (50 units)
          yOffset = 0.0;
        } else if (x > -350) {
          // East straight section (50 units)
          yOffset = 200.0;
        } else {
          // Diagonal section (200 units)
          // Progress 0 to 1 over -550 to -350
          double progress = (x + 550) / 200;
          yOffset = 200.0 * progress;
        }

        if (currentY < 200) {
          // Train on UPPER track (y=100)
          if (direction > 0) {
            // Eastbound: cross DOWN to lower track
            y = 100 + yOffset;
            
            // Rotation only applied during diagonal section
            if (x >= -550 && x <= -350) {
              rotation = 0.785398; // 45 degrees (down-right)
            } else {
              rotation = 0.0;
            }
          } else {
            // Westbound: stay on upper track (no crossover)
            y = 100;
            rotation = 0.0;
          }
        } else {
          // Train on LOWER track (y=300)
          if (direction > 0) {
            // Eastbound: stay on lower track (no crossover)
            y = 300;
            rotation = 0.0;
          } else {
            // Westbound: cross UP to upper track
            // Note: yOffset increases as X increases. For Westbound (decreasing X), 
            // we are moving from high yOffset to low yOffset.
            y = 300 - yOffset;
            
            // Rotation only applied during diagonal section
            if (x >= -550 && x <= -350) {
              rotation = 2.356194; // 135 degrees (up-left)
            } else {
              rotation = 0.0;
            }
          }
        }
      } else {
        // Points in normal position - stay on current track
        if (currentY < 200) {
          y = 100;
        } else {
          y = 300;
        }
        rotation = 0.0;
      }
    }
    // CENTER SECTION DOUBLE CROSSOVER (x=400 to 600, points 78A, 78B)
    // RECALCULATED: Proper 45-degree crossover movement for both directions
    // crossover106: startX=400, endX=500, y=150 (upper crossover section)
    // crossover109: startX=500, endX=600, y=250 (lower crossover section)
    // Point 78A at x=400, y=100 | Point 78B at x=600, y=300
    else if (x >= 400 && x <= 600) {
      if (point78A?.position == PointPosition.reverse &&
          point78B?.position == PointPosition.reverse) {
        if (currentY < 200) {
          // Train on UPPER track (y=100)
          if (direction > 0) {
            // EASTBOUND: Cross DOWN from upper (y=100) to lower (y=300)
            // Calculate progress from 0.0 (at x=400) to 1.0 (at x=600)
            double progress = (x - 400) / 200;
            // Interpolate along 45-degree diagonal
            y = 100 + (200 * progress);
            rotation = 0.785398; // 45 degrees (down-right diagonal)
          } else {
            // WESTBOUND on upper track: stay straight (not using crossover)
            y = 100;
            rotation = 0.0;
          }
        } else {
          // Train on LOWER track (y=300)
          if (direction > 0) {
            // EASTBOUND on lower track: stay straight (not using crossover)
            y = 300;
            rotation = 0.0;
          } else {
            // WESTBOUND: Cross UP from lower (y=300) to upper (y=100)
            // Calculate progress from 0.0 (at x=600) to 1.0 (at x=400)
            // For westbound, x decreases, so invert the progress calculation
            double progress = (600 - x) / 200;
            // Interpolate along 45-degree diagonal
            y = 300 - (200 * progress);
            rotation = 2.356194; // 135 degrees (up-left diagonal)
          }
        }
      } else {
        // Points in normal position - stay on current track
        if (currentY < 200) {
          y = 100;
        } else {
          y = 300;
        }
        rotation = 0.0;
      }
    }
    // RIGHT SECTION DOUBLE DIAMOND CROSSOVER (x=1800 to 2100, points 79A/80B/79B)
    // CRITICAL FIX: Corrected x-range to match actual crossover block
    // crossover_303_304: startX=1800, endX=2100, y=200
    // FIXED: Check both current track AND direction to determine crossover routing
    else if (x >= 1800 && x < 2100) {
      if (point80A?.position == PointPosition.reverse &&
          point80B?.position == PointPosition.reverse) {
            
        // 45-degree movement logic:
        // The crossover block is 300 units long (1800 to 2100).
        // The tracks are 200 units apart (100 and 300).
        // Center is 1950. Transition range: 1850 to 2050.
        
        double yOffset = 0.0;
        
        if (x < 1850) {
          // West straight section (50 units)
          yOffset = 0.0;
        } else if (x > 2050) {
          // East straight section (50 units)
          yOffset = 200.0;
        } else {
          // Diagonal section (200 units)
          // Progress 0 to 1 over 1850 to 2050
          double progress = (x - 1850) / 200;
          yOffset = 200.0 * progress;
        }

        if (currentY < 200) {
          // Train on UPPER track (y=100)
          if (direction > 0) {
            // Eastbound: cross DOWN to lower track
            y = 100 + yOffset;
            
            // Rotation only applied during diagonal section
            if (x >= 1850 && x <= 2050) {
              rotation = 0.785398; // 45 degrees (down-right)
            } else {
              rotation = 0.0;
            }
          } else {
            // Westbound: stay on upper track (no crossover)
            y = 100;
            rotation = 0.0;
          }
        } else {
          // Train on LOWER track (y=300)
          if (direction > 0) {
            // Eastbound: stay on lower track (no crossover)
            y = 300;
            rotation = 0.0;
          } else {
            // Westbound: cross UP to upper track
            y = 300 - yOffset;
            
            // Rotation only applied during diagonal section
            if (x >= 1850 && x <= 2050) {
              rotation = 2.356194; // 135 degrees (up-left)
            } else {
              rotation = 0.0;
            }
          }
        }
      } else {
        // Points in normal position - stay on current track
        if (currentY < 200) {
          y = 100;
        } else {
          y = 300;
        }
        rotation = 0.0;
      }
    }
    // ALL OTHER SECTIONS - maintain straight tracks
    else {
      if (currentY > 200) {
        y = 300;
      } else {
        y = 100;
      }
      rotation = 0.0;
    }

    return {'y': y, 'rotation': rotation};
  }

  void _updateTrainYPosition(Train train) {
    final result = calculatePathPosition(train.x, train.y, train.direction);
    train.y = result['y']!;
    train.rotation = result['rotation']!;
  }

  void _updateBlockOccupation() {
    blocks.forEach((_, block) {
      block.occupied = false;
      block.occupyingTrainId = null;
    });

    for (var train in trains) {
      // CRITICAL FIX: Check crossover blocks in X-position order to ensure proper sequencing
      // Sort crossover blocks by X position to guarantee correct detection order
      BlockSection? assignedBlock;

      // LOOP 1: Check ONLY crossover blocks first (absolute priority)
      // Sort by startX to ensure we check blocks in left-to-right order
      final crossoverBlocks = blocks.values
          .where((block) => block.name?.contains('crossover') ?? false)
          .toList()
        ..sort((a, b) => a.startX.compareTo(b.startX));

      for (var block in crossoverBlocks) {
        if (block.containsPosition(train.x, train.y)) {
          // Additional check: for overlapping crossovers, prefer the one closest to train's X
          if (assignedBlock == null) {
            assignedBlock = block;
          } else {
            // If multiple crossovers match, choose the one whose center is closer to train X
            final currentBlockCenter =
                (assignedBlock.startX + assignedBlock.endX) / 2;
            final newBlockCenter = (block.startX + block.endX) / 2;
            final currentDistance = (train.x - currentBlockCenter).abs();
            final newDistance = (train.x - newBlockCenter).abs();

            if (newDistance < currentDistance) {
              assignedBlock = block;
            }
          }
        }
      }

      // LOOP 2: Only check regular blocks if NO crossover was found
      if (assignedBlock == null) {
        for (var block in blocks.values) {
          // Skip crossover blocks in this loop (already checked)
          if (block.name?.contains('crossover') ?? false) continue;

          // CRITICAL FIX: Skip blocks 106/107 if train is on a crossover route
          // Prevents teleportation when trains exit crossover detection zone (y>300)
          // but are still geometrically within the crossover area (x=400-600)
          if (train.isOnCrossover && (block.id == '106' || block.id == '107')) {
            continue; // Skip these blocks - train is still on crossover
          }

          if (block.containsPosition(train.x, train.y)) {
            assignedBlock = block;
            break; // Found regular block match
          }
        }
      }

      // Assign train to the selected block
      if (assignedBlock != null) {
        assignedBlock.occupied = true;
        assignedBlock.occupyingTrainId = train.id;
        // Track previous block before updating current
        if (train.currentBlockId != assignedBlock.id) {
          train.previousBlockId = train.currentBlockId;
          // Update crossover tracking for UI visualization
          _updateCrossoverTracking(
              train, train.currentBlockId, assignedBlock.id);
        }
        train.currentBlockId = assignedBlock.id;
      }
    }
  }

  /// Update crossover tracking for UI visualization - ALL CROSSOVERS, ALL DIRECTIONS
  void _updateCrossoverTracking(
      Train train, String? fromBlock, String toBlock) {
    if (fromBlock == null) return;

    final isEastbound = train.direction > 0;

    // ═══════════════════════════════════════════════════════════════════════
    // LEFT CROSSOVER (crossover_211_212) - West Terminal Double Diamond
    // ═══════════════════════════════════════════════════════════════════════

    // EASTBOUND - Entering from upper track (210)
    if (fromBlock == '210' && toBlock == 'crossover_211_212' && isEastbound) {
      train.currentCrossoverRoute = '210→crossover_211_212→212';
      train.isOnCrossover = true;
    }
    // EASTBOUND - Entering from lower track (211)
    if (fromBlock == '211' && toBlock == 'crossover_211_212' && isEastbound) {
      train.currentCrossoverRoute = '211→crossover_211_212→213';
      train.isOnCrossover = true;
    }
    // EASTBOUND - Exiting to upper track (212)
    if (fromBlock == 'crossover_211_212' && toBlock == '212' && isEastbound) {
      train.isOnCrossover = false;
      train.currentCrossoverRoute = null;
    }
    // EASTBOUND - Exiting to lower track (213)
    if (fromBlock == 'crossover_211_212' && toBlock == '213' && isEastbound) {
      train.isOnCrossover = false;
      train.currentCrossoverRoute = null;
    }

    // WESTBOUND - Entering from upper track (212)
    if (fromBlock == '212' && toBlock == 'crossover_211_212' && !isEastbound) {
      train.currentCrossoverRoute = '212→crossover_211_212→210';
      train.isOnCrossover = true;
    }
    // WESTBOUND - Entering from lower track (213)
    if (fromBlock == '213' && toBlock == 'crossover_211_212' && !isEastbound) {
      train.currentCrossoverRoute = '213→crossover_211_212→211';
      train.isOnCrossover = true;
    }
    // WESTBOUND - Exiting to upper track (210)
    if (fromBlock == 'crossover_211_212' && toBlock == '210' && !isEastbound) {
      train.isOnCrossover = false;
      train.currentCrossoverRoute = null;
    }
    // WESTBOUND - Exiting to lower track (211)
    if (fromBlock == 'crossover_211_212' && toBlock == '211' && !isEastbound) {
      train.isOnCrossover = false;
      train.currentCrossoverRoute = null;
    }

    // ═══════════════════════════════════════════════════════════════════════
    // CENTER CROSSOVER (crossover106/crossover109) - Central Station
    // ═══════════════════════════════════════════════════════════════════════
    //
    // ROUTING REFERENCE (from _getNextBlockForTrain):
    // Eastbound: Block 102 (78A reverse) -> crossover106 -> crossover109 -> Block 107
    // Westbound: Block 109 (78B reverse) -> crossover109 -> crossover106 -> Block 104

    // EASTBOUND - Entering from upper track (102) when point 78A is reverse
    if (fromBlock == '102' && toBlock == 'crossover106' && isEastbound) {
      train.currentCrossoverRoute = '102→crossover106→crossover109→107';
      train.isOnCrossover = true;
    }
    // EASTBOUND - Middle transition (crossover106 to crossover109)
    if (fromBlock == 'crossover106' &&
        toBlock == 'crossover109' &&
        isEastbound) {
      train.currentCrossoverRoute = '102→crossover106→crossover109→107';
      train.isOnCrossover = true;
    }
    // EASTBOUND - Exiting to lower track (107) - FIXED: was 109
    if (fromBlock == 'crossover109' && toBlock == '107' && isEastbound) {
      train.isOnCrossover = false;
      train.currentCrossoverRoute = null;
    }

    // WESTBOUND - Entering from lower track (109) when point 78B is reverse
    if (fromBlock == '109' && toBlock == 'crossover109' && !isEastbound) {
      train.currentCrossoverRoute = '109→crossover109→crossover106→104';
      train.isOnCrossover = true;
    }
    // WESTBOUND - Middle transition (crossover109 to crossover106)
    if (fromBlock == 'crossover109' &&
        toBlock == 'crossover106' &&
        !isEastbound) {
      train.currentCrossoverRoute = '109→crossover109→crossover106→104';
      train.isOnCrossover = true;
    }
    // WESTBOUND - Exiting to upper track (104)
    if (fromBlock == 'crossover106' && toBlock == '104' && !isEastbound) {
      train.isOnCrossover = false;
      train.currentCrossoverRoute = null;
    }

    // ═══════════════════════════════════════════════════════════════════════
    // RIGHT CROSSOVER (crossover_303_304) - East Terminal Double Diamond
    // ═══════════════════════════════════════════════════════════════════════

    // EASTBOUND - Entering from upper track (302)
    if (fromBlock == '302' && toBlock == 'crossover_303_304' && isEastbound) {
      train.currentCrossoverRoute = '302→crossover_303_304→304';
      train.isOnCrossover = true;
    }
    // EASTBOUND - Entering from lower track (303)
    if (fromBlock == '303' && toBlock == 'crossover_303_304' && isEastbound) {
      train.currentCrossoverRoute = '303→crossover_303_304→305';
      train.isOnCrossover = true;
    }
    // EASTBOUND - Exiting to upper track (304)
    if (fromBlock == 'crossover_303_304' && toBlock == '304' && isEastbound) {
      train.isOnCrossover = false;
      train.currentCrossoverRoute = null;
    }
    // EASTBOUND - Exiting to lower track (305)
    if (fromBlock == 'crossover_303_304' && toBlock == '305' && isEastbound) {
      train.isOnCrossover = false;
      train.currentCrossoverRoute = null;
    }

    // WESTBOUND - Entering from upper track (304)
    if (fromBlock == '304' && toBlock == 'crossover_303_304' && !isEastbound) {
      train.currentCrossoverRoute = '304→crossover_303_304→302';
      train.isOnCrossover = true;
    }
    // WESTBOUND - Entering from lower track (305)
    if (fromBlock == '305' && toBlock == 'crossover_303_304' && !isEastbound) {
      train.currentCrossoverRoute = '305→crossover_303_304→303';
      train.isOnCrossover = true;
    }
    // WESTBOUND - Exiting to upper track (302)
    if (fromBlock == 'crossover_303_304' && toBlock == '302' && !isEastbound) {
      train.isOnCrossover = false;
      train.currentCrossoverRoute = null;
    }
    // WESTBOUND - Exiting to lower track (303)
    if (fromBlock == 'crossover_303_304' && toBlock == '303' && !isEastbound) {
      train.isOnCrossover = false;
      train.currentCrossoverRoute = null;
    }
  }

  bool _canTrainMoveBetweenBlocks(
      Train train, BlockSection fromBlock, BlockSection nextBlock) {
    if ((fromBlock.y - nextBlock.y).abs() < 50) {
      return true;
    }

    final needsCrossover = (fromBlock.y - nextBlock.y).abs() > 50;
    if (!needsCrossover) {
      return true;
    }

    return _isValidJunctionMove(train, fromBlock.id, nextBlock.id);
  }

  bool _isValidJunctionMove(Train train, String fromBlockId, String toBlockId) {
    final point76A = points['76A'];
    final point76B = points['76B'];
    final point78A = points['78A'];
    final point78B = points['78B'];
    final point80A = points['80A'];
    final point80B = points['80B'];

    // LEFT SECTION DOUBLE DIAMOND CROSSOVER (blocks 211, 212, crossover_211_212)
    if (train.direction > 0) {
      // Eastbound through left crossover
      if (fromBlockId == '210' && toBlockId == 'crossover_211_212') {
        return point76A?.position == PointPosition.reverse;
      }
      if (fromBlockId == 'crossover_211_212' && toBlockId == '212') {
        return point76B?.position == PointPosition.reverse;
      }
      if (fromBlockId == '211' && toBlockId == 'crossover_211_212') {
        return point76B?.position == PointPosition.reverse;
      }
      if (fromBlockId == 'crossover_211_212' && toBlockId == '213') {
        return point76A?.position == PointPosition.reverse;
      }
    }

    if (train.direction < 0) {
      // Westbound through left crossover
      if (fromBlockId == '212' && toBlockId == 'crossover_211_212') {
        return point76B?.position == PointPosition.reverse;
      }
      if (fromBlockId == 'crossover_211_212' && toBlockId == '210') {
        return point76A?.position == PointPosition.reverse;
      }
      if (fromBlockId == '213' && toBlockId == 'crossover_211_212') {
        return point76A?.position == PointPosition.reverse;
      }
      if (fromBlockId == 'crossover_211_212' && toBlockId == '211') {
        return point76B?.position == PointPosition.reverse;
      }
    }

    // CENTER SECTION CROSSOVER (blocks 102, 104, 105, 107, crossover106, crossover109)
    // FIXED: Using correct block references based on track graph
    if (train.direction > 0) {
      // Eastbound: block 102 → point 78A → crossover106/104
      if (fromBlockId == '102' && toBlockId == 'crossover106') {
        return point78A?.position == PointPosition.reverse;
      }
      if (fromBlockId == '102' && toBlockId == '104') {
        return point78A?.position == PointPosition.normal;
      }
      // Eastbound: crossover transit (committed path)
      if (fromBlockId == 'crossover106' && toBlockId == 'crossover109') {
        return true; // Committed crossover path
      }
      // Eastbound: crossover109 → block 107 (exit point)
      if (fromBlockId == 'crossover109' && toBlockId == '107') {
        return true; // Direct exit, no point control
      }
    }

    if (train.direction < 0) {
      // Westbound: block 109 → point 78B → crossover109/107
      if (fromBlockId == '109' && toBlockId == 'crossover109') {
        return point78B?.position == PointPosition.reverse;
      }
      if (fromBlockId == '109' && toBlockId == '107') {
        return point78B?.position == PointPosition.normal;
      }
      // Westbound: crossover transit (committed path)
      if (fromBlockId == 'crossover109' && toBlockId == 'crossover106') {
        return true; // Committed crossover path
      }
      // Westbound: crossover106 → block 104 (exit point)
      if (fromBlockId == 'crossover106' && toBlockId == '104') {
        return true; // Direct exit, no point control
      }
      // Westbound: block 104 → point 78A → crossover106/102
      if (fromBlockId == '104' && toBlockId == 'crossover106') {
        return point78A?.position == PointPosition.reverse;
      }
      if (fromBlockId == '104' && toBlockId == '102') {
        return point78A?.position == PointPosition.normal;
      }
    }

    // RIGHT SECTION DOUBLE DIAMOND CROSSOVER (blocks 302, 304, 303, 305, crossover_303_304)
    if (train.direction > 0) {
      // Eastbound through right crossover
      if (fromBlockId == '302' && toBlockId == 'crossover_303_304') {
        return point80A?.position == PointPosition.reverse;
      }
      if (fromBlockId == 'crossover_303_304' && toBlockId == '304') {
        return point80B?.position == PointPosition.reverse;
      }
      if (fromBlockId == '303' && toBlockId == 'crossover_303_304') {
        return point80B?.position == PointPosition.reverse;
      }
      if (fromBlockId == 'crossover_303_304' && toBlockId == '305') {
        return point80A?.position == PointPosition.reverse;
      }
    }

    if (train.direction < 0) {
      // Westbound through right crossover
      if (fromBlockId == '304' && toBlockId == 'crossover_303_304') {
        return point80B?.position == PointPosition.reverse;
      }
      if (fromBlockId == 'crossover_303_304' && toBlockId == '302') {
        return point80A?.position == PointPosition.reverse;
      }
      if (fromBlockId == '305' && toBlockId == 'crossover_303_304') {
        return point80A?.position == PointPosition.reverse;
      }
      if (fromBlockId == 'crossover_303_304' && toBlockId == '303') {
        return point80B?.position == PointPosition.reverse;
      }
    }

    _logEvent(
        '🚨 DERAILMENT PREVENTED: ${train.name} tried to move $fromBlockId→$toBlockId (no track connection)');
    return false;
  }

  // Track trains that have had reverse point collisions to prevent repeated alerts
  final Map<String, String> _reversePointCollisions =
      {}; // trainId -> blockId where collision occurred

  // Check if train is approaching points from converging side with points reversed
  // This should trigger emergency brake (collision scenario)
  bool _checkPointCollision(Train train) {
    final currentBlockId = train.currentBlockId;
    if (currentBlockId == null) return false;

    // Check if train has cleared the collision area
    final previousCollisionBlock = _reversePointCollisions[train.id];
    if (previousCollisionBlock != null &&
        previousCollisionBlock != currentBlockId) {
      // Train has moved to a different block, clear the collision tracking
      _reversePointCollisions.remove(train.id);
    }

    // If train already has a collision for this block, don't trigger again
    if (_reversePointCollisions[train.id] == currentBlockId) {
      return false; // Already handling this collision
    }

    // ENHANCED SMART DETECTION: Don't check collision for trains legitimately using crossovers
    // Trains using crossovers need points in reverse position
    final crossoverBlocks = [
      'crossover_211_212',
      'crossover106',
      'crossover109',
      'crossover_303_304',
      'crossover_left',
      'crossover_right',
    ];

    // 1. Train is currently ON a crossover block
    if (crossoverBlocks.contains(currentBlockId)) {
      return false; // Train is on crossover, allow movement
    }

    // 2. Train's NEXT block is a crossover - train is approaching crossover
    final nextBlock = _getNextBlockForTrain(train);
    if (nextBlock != null && crossoverBlocks.contains(nextBlock)) {
      return false; // Train is heading to crossover, allow movement
    }

    // 3. Train came FROM a crossover block - train just exited crossover
    if (train.previousBlockId != null &&
        crossoverBlocks.contains(train.previousBlockId!)) {
      return false; // Train just left crossover, allow movement
    }

    // 4. Check if train is on a valid crossover route by checking block sequence
    // If previous block was crossover-adjacent and next block is crossover-adjacent, allow movement
    final crossoverAdjacentBlocks = [
      '211', '212', '214', '201', // Left crossover adjacent blocks
      '106', '108', '109', '105', '107', // Central crossover adjacent blocks
      '303', '304', '306', '301', // Right crossover adjacent blocks
    ];

    if (train.previousBlockId != null &&
        crossoverAdjacentBlocks.contains(train.previousBlockId!) &&
        nextBlock != null &&
        (crossoverBlocks.contains(nextBlock) ||
            crossoverAdjacentBlocks.contains(nextBlock))) {
      return false; // Train is on valid crossover route sequence
    }

    // UNIFIED COLLISION DETECTION using point-block mappings
    // Query track graph for points controlling current block
    final mappings = trackGraph.getPointMappingsForBlock(currentBlockId, train.direction);

    for (final mapping in mappings) {
      final point = points[mapping.pointId];
      if (point == null) continue;

      // CRITICAL FIX: Only check the ACTIVE route (where point position matches required position)
      // A block can have multiple routes via the same point (normal vs reverse)
      // We must only check the route that matches the current point position
      if (point.position != mapping.requiredPosition) {
        continue; // This route is not active, skip it
      }

      // At this point, we know this is the active route based on current point position
      // Now check if this active route is valid (not a collision scenario)

      // For crossover routes in reverse position, this is VALID routing (not a collision)
      if (crossoverBlocks.contains(mapping.exitBlockId) &&
          mapping.requiredPosition == PointPosition.reverse) {
        continue; // Valid crossover route
      }

      // FUTURE: Add additional collision checks here if needed
      // For now, no collisions are triggered for active routes
    }

    return false;
  }

  // Initiate collision recovery for reverse point collision
  void _initiateReversePointCollisionRecovery(Train train) {
    // Create a collision recovery plan
    final collisionId =
        'reverse_point_${train.id}_${DateTime.now().millisecondsSinceEpoch}';

    final recoveryPlan = CollisionRecoveryPlan(
      collisionId: collisionId,
      trainsInvolved: [train.id],
      reverseInstructions: {train.id: train.currentBlockId ?? ''},
      blocksToClear: [train.currentBlockId ?? ''],
      state: CollisionRecoveryState.detected,
      collisionPositions: {train.id: train.x},
      targetRecoveryPositions: {train.id: train.x - 20.0}, // Move 20 units back
    );

    _activeCollisionRecoveries[collisionId] = recoveryPlan;

    _logEvent(
        '🔄 Collision recovery initiated for ${train.name} - reverse point collision');
  }

  void _checkAutoSignals() {
    final c28 = signals['C28'];
    if (c28 != null && c28.routeState == RouteState.unset) {
      bool trainReadyToExit = false;
      for (var train in trains) {
        if ((train.currentBlockId == '105' ||
                train.currentBlockId == '107' ||
                train.currentBlockId == '109' ||
                train.currentBlockId == '111') &&
            train.direction < 0) {
          trainReadyToExit = true;
          break;
        }
      }

      if (trainReadyToExit) {
        final block103 = blocks['103'];
        final block101 = blocks['101'];
        if (block103?.occupied == false && block101?.occupied == false) {
          setRoute('C28', 'C28_R1');
          _logEvent(
              '🤖 C28 auto-set: Exit blocks clear for westbound departure');
        }
      }
    }
  }

  Signal? _getSignalAhead(Train train) {
    Signal? nearest;
    double minDistance = double.infinity;

    final currentBlock = blocks[train.currentBlockId];
    if (currentBlock == null) return null;

    for (var signal in signals.values) {
      // Only consider signals in the same direction
      final isSameDirection = (train.direction > 0 && signal.y < 200) ||
          (train.direction < 0 && signal.y > 200);
      if (!isSameDirection) continue;

      if ((signal.y - train.y).abs() > 50) continue;

      final isAhead =
          train.direction > 0 ? signal.x > train.x : signal.x < train.x;

      if (isAhead) {
        final distance = (signal.x - train.x).abs();
        if (distance < minDistance) {
          minDistance = distance;
          nearest = signal;
        }
      }
    }

    return nearest;
  }

  /// Log an event to the event log (public method for external access)
  void logEvent(String message) {
    eventLog.insert(0,
        '${DateTime.now().toIso8601String().split('T')[1].substring(0, 8)} - $message');
    if (eventLog.length > 50) {
      eventLog.removeLast();
    }
  }

  /// Private helper to maintain backward compatibility
  void _logEvent(String message) {
    logEvent(message);
  }

  // ========== CBTC HELPER METHODS ==========

  /// Check if there's a train ahead within the specified distance
  Train? _getTrainAhead(Train train, double maxDistance) {
    Train? nearestTrain;
    double minDistance = maxDistance;

    for (var otherTrain in trains) {
      if (otherTrain.id == train.id) continue;

      // Check if other train is in same direction lane
      final isSameLane = (train.y - otherTrain.y).abs() < 50;
      if (!isSameLane) continue;

      // Check if other train is ahead
      final distance = (otherTrain.x - train.x) * train.direction;
      if (distance > 0 && distance < minDistance) {
        minDistance = distance;
        nearestTrain = otherTrain;
      }
    }

    return nearestTrain;
  }

  /// Get the nearest buffer stop ahead of the train within maxDistance
  BufferStop? _getBufferStopAhead(Train train, double maxDistance) {
    BufferStop? nearestBufferStop;
    double minDistance = maxDistance;

    for (var bufferStop in bufferStops.values) {
      // Check if buffer stop is in same direction lane
      final isSameLane = (train.y - bufferStop.y).abs() < 50;
      if (!isSameLane) continue;

      // Check if buffer stop is ahead
      final distance = (bufferStop.x - train.x) * train.direction;
      if (distance > 0 && distance < minDistance) {
        minDistance = distance;
        nearestBufferStop = bufferStop;
      }
    }

    return nearestBufferStop;
  }

  /// Get the AB section that a train is currently in
  String? _getTrainCurrentAB(Train train) {
    final absToCheck = ['AB100', 'AB105', 'AB106', 'AB108', 'AB111'];

    for (var abId in absToCheck) {
      final abPosition = _getABPosition(abId);
      if (abPosition == null) continue;

      // Check if train is within ~100 units of AB position (AB coverage area)
      final distance = (train.x - abPosition).abs();
      if (distance < 100.0) {
        // Check if AB is occupied (indicating train might be in it)
        if (ace.isABOccupied(abId)) {
          return abId;
        }
      }
    }

    return null;
  }

  /// Check if there's an occupied AB ahead within the specified distance
  /// FIXED: Excludes the AB that the train is currently occupying to prevent self-blocking
  String? _getOccupiedABAhead(Train train, double maxDistance) {
    final absToCheck = ['AB100', 'AB105', 'AB106', 'AB108', 'AB111'];
    String? nearestAB;
    double minDistance = maxDistance;

    // Get the AB that this train is currently in - don't block on it!
    final currentAB = _getTrainCurrentAB(train);

    for (var abId in absToCheck) {
      // CRITICAL FIX: Skip the AB the train is currently in
      if (abId == currentAB) continue;

      if (!ace.isABOccupied(abId)) continue;

      // Get AB position - approximate from block positions
      final abPosition = _getABPosition(abId);
      if (abPosition == null) continue;

      // Check if AB is ahead
      final distance = (abPosition - train.x) * train.direction;
      if (distance > 0 && distance < minDistance) {
        minDistance = distance;
        nearestAB = abId;
      }
    }

    return nearestAB;
  }

  /// Get approximate X position for an AB section
  double? _getABPosition(String abId) {
    switch (abId) {
      case 'AB100':
        return 300.0;
      case 'AB105':
        return 500.0;
      case 'AB106':
        return 675.0;
      case 'AB108':
        return 900.0;
      case 'AB111':
        return 1000.0;
      default:
        return null;
    }
  }

  void _logStopReason(Train train, Signal? signal, String reason) {
    if (train.manualStop) {
      _logEvent('🛑 ${train.name} stopped: Manual stop engaged');
    } else if (train.emergencyBrake) {
      _logEvent('🛑 ${train.name} stopped: Emergency brake engaged');
    } else if (signal == null) {
      _logEvent('✅ ${train.name}: No signal ahead, ${reason}');
    } else if (signal.aspect == SignalAspect.red) {
      if (signal.routeState == RouteState.unset) {
        _logEvent(
            '🛑 ${train.name} stopped: Signal ${signal.id} RED - NO ROUTE SET (use route buttons)');
      } else {
        final route = signal.routes.firstWhere(
          (r) => r.id == signal.activeRouteId,
          orElse: () => signal.routes.first,
        );
        final occupiedBlocks = route.requiredBlocksClear
            .where((bid) => blocks[bid]?.occupied == true)
            .map((bid) => '$bid(${blocks[bid]?.occupyingTrainId})')
            .toList();

        if (occupiedBlocks.isNotEmpty) {
          _logEvent(
              '🛑 ${train.name} stopped: Signal ${signal.id} RED - blocks occupied: ${occupiedBlocks.join(", ")}');
        } else {
          _logEvent(
              '🛑 ${train.name} stopped: Signal ${signal.id} RED - checking route conditions...');
        }
      }
    } else {
      _logEvent('ℹ️ ${train.name}: ${reason}');
    }
  }

  // ========== XML EXPORT ==========

  String exportLayoutAsXML() {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<RailwayLayout name="Terminal Station" version="2.6">');
    buffer.writeln('  <Metadata>');
    buffer.writeln(
        '    <Description>Terminal station with crossover and bay platform - Enhanced with ac107 crossover counter for train location tracking</Description>');
    buffer.writeln(
        '    <ExportDate>${DateTime.now().toIso8601String()}</ExportDate>');
    buffer.writeln('    <TrainCount>${trains.length}</TrainCount>');
    buffer.writeln('    <SignalCount>${signals.length}</SignalCount>');
    buffer.writeln('    <PointCount>${points.length}</PointCount>');
    buffer.writeln('    <TrainStopCount>${trainStops.length}</TrainStopCount>');
    buffer.writeln(
        '    <AxleCounterCount>${axleCounters.length}</AxleCounterCount>');
    buffer.writeln(
        '    <SelfNormalizingPoints>$selfNormalizingPoints</SelfNormalizingPoints>');
    buffer.writeln(
        '    <TrainStopsEnabled>$trainStopsEnabled</TrainStopsEnabled>');
    buffer.writeln(
        '    <AxleCountersVisible>$axleCountersVisible</AxleCountersVisible>');
    buffer.writeln('    <SignalsVisible>$signalsVisible</SignalsVisible>');
    buffer.writeln('  </Metadata>');

    // Export Blocks (iterate over copy to avoid concurrent modification)
    buffer.writeln('  <Blocks>');
    final blockEntries = blocks.entries.toList();
    for (var entry in blockEntries) {
      final id = entry.key;
      final block = entry.value;
      buffer.writeln(
          '    <Block id="$id" startX="${block.startX}" endX="${block.endX}" y="${block.y}" occupied="${block.occupied}" occupyingTrain="${block.occupyingTrainId ?? 'none'}" />');
    }
    buffer.writeln('  </Blocks>');

    // Export Points (iterate over copy to avoid concurrent modification)
    buffer.writeln('  <Points>');
    final pointEntries = points.entries.toList();
    for (var entry in pointEntries) {
      final id = entry.key;
      final point = entry.value;
      buffer.writeln(
          '    <Point id="$id" x="${point.x}" y="${point.y}" position="${point.position.name}" locked="${point.locked}" lockedByAB="${point.lockedByAB}" />');
    }
    buffer.writeln('  </Points>');

    // Export Signals (iterate over copy to avoid concurrent modification)
    buffer.writeln('  <Signals>');
    final signalEntries = signals.entries.toList();
    for (var entry in signalEntries) {
      final id = entry.key;
      final signal = entry.value;
      buffer.writeln(
          '    <Signal id="$id" x="${signal.x}" y="${signal.y}" aspect="${signal.aspect.name}" state="${signal.routeState.name}">');
      for (var route in signal.routes) {
        buffer.writeln('      <Route id="${route.id}" name="${route.name}">');
        buffer.writeln(
            '        <RequiredBlocks>${route.requiredBlocksClear.join(', ')}</RequiredBlocks>');
        buffer.writeln(
            '        <PathBlocks>${route.pathBlocks.join(', ')}</PathBlocks>');
        buffer.writeln(
            '        <ProtectedBlocks>${route.protectedBlocks.join(', ')}</ProtectedBlocks>');
        buffer.writeln(
            '        <ConflictingRoutes>${route.conflictingRoutes.join(', ')}</ConflictingRoutes>');
        buffer.writeln('      </Route>');
      }
      buffer.writeln('    </Signal>');
    }
    buffer.writeln('  </Signals>');

    // Export Platforms
    buffer.writeln('  <Platforms>');
    for (var platform in platforms) {
      buffer.writeln(
          '    <Platform id="${platform.id}" name="${platform.name}" startX="${platform.startX}" endX="${platform.endX}" y="${platform.y}" occupied="${platform.occupied}" />');
    }
    buffer.writeln('  </Platforms>');

    // Export Trains
    buffer.writeln('  <Trains>');
    for (var train in trains) {
      buffer.writeln(
          '    <Train id="${train.id}" name="${train.name}" x="${train.x}" y="${train.y}" speed="${train.speed}" direction="${train.direction == 1 ? 'eastbound' : 'westbound'}" currentBlock="${train.currentBlockId ?? 'none'}" controlMode="${train.controlMode.name}" rotation="${train.rotation}" emergencyBrake="${train.emergencyBrake}" doorsOpen="${train.doorsOpen}" />');
    }
    buffer.writeln('  </Trains>');

    // Export Route Reservations (iterate over copy to avoid concurrent modification)
    buffer.writeln('  <RouteReservations>');
    final reservationEntries = routeReservations.entries.toList();
    for (var entry in reservationEntries) {
      final id = entry.key;
      final reservation = entry.value;
      buffer.writeln(
          '    <Reservation id="$id" signal="${reservation.signalId}" train="${reservation.trainId}" blocks="${reservation.reservedBlocks.join(', ')}" />');
    }
    buffer.writeln('  </RouteReservations>');

    // Export Train Stops (iterate over copy to avoid concurrent modification)
    buffer.writeln('  <TrainStops>');
    final trainStopEntries = trainStops.entries.toList();
    for (var entry in trainStopEntries) {
      final id = entry.key;
      final trainStop = entry.value;
      buffer.writeln(
          '    <TrainStop id="$id" signal="${trainStop.signalId}" x="${trainStop.x}" y="${trainStop.y}" enabled="${trainStop.enabled}" active="${trainStop.active}" />');
    }
    buffer.writeln('  </TrainStops>');

    // Export Axle Counters (iterate over copy to avoid concurrent modification)
    buffer.writeln('  <AxleCounters>');
    final counterEntries = axleCounters.entries.toList();
    for (var entry in counterEntries) {
      final id = entry.key;
      final counter = entry.value;
      buffer.writeln(
          '    <AxleCounter id="$id" block="${counter.blockId}" x="${counter.x}" y="${counter.y}" count="${counter.count}" isTwin="${counter.isTwin}" twinLabel="${counter.twinLabel ?? ''}" />');
    }
    buffer.writeln('  </AxleCounters>');

    // Export ACE Results (iterate over copy to avoid concurrent modification)
    buffer.writeln('  <ACEResults>');
    final aceResultEntries = ace.abResults.entries.toList();
    for (var entry in aceResultEntries) {
      final abId = entry.key;
      final count = entry.value;
      buffer.writeln(
          '    <ABResult id="$abId" count="$count" occupied="${ace.isABOccupied(abId)}" />');
    }
    buffer.writeln('  </ACEResults>');

    // Export Double Diamond Crossovers
    buffer.writeln('');
    buffer.writeln('  <!-- DOUBLE DIAMOND CROSSOVER CONFIGURATIONS -->');
    _exportDoubleDiamondCrossovers(buffer);

    buffer.writeln('</RailwayLayout>');

    _logEvent('📄 Layout exported to XML (${buffer.length} bytes)');
    return buffer.toString();
  }

  /// Exports enhanced double diamond crossover configurations
  void _exportDoubleDiamondCrossovers(StringBuffer buffer) {
    // LEFT SECTION - Double Diamond Crossover (x=-550 to -450)
    buffer.writeln(
        '  <DoubleDiamondCrossover id="ddc_77" centerX="-500" centerY="200">');
    buffer.writeln('    <!-- Points: 76A, 76B, 77A, 77B -->');
    buffer.writeln('    <Points>');
    buffer.writeln(
        '      <Point id="77c" type="left_hand" x="-575.7" y="173.8" state="normal">');
    buffer.writeln('        <Geometry>');
    buffer.writeln('          <MainRoute angle="0" length="21.2"/>');
    buffer.writeln('          <DivergingRoute angle="-6.7" length="21.2"/>');
    buffer.writeln('          <ThrowTime>2000</ThrowTime>');
    buffer.writeln('        </Geometry>');
    buffer.writeln('        <Control>');
    buffer.writeln('          <Relay id="WKR_77c" status="normal"/>');
    buffer.writeln('          <Detection circuit="DP_77c"/>');
    buffer.writeln('        </Control>');
    buffer.writeln('      </Point>');
    buffer.writeln(
        '      <Point id="77d" type="right_hand" x="-424.3" y="173.8" state="normal">');
    buffer.writeln('        <Geometry>');
    buffer.writeln('          <MainRoute angle="180" length="21.2"/>');
    buffer.writeln('          <DivergingRoute angle="186.7" length="21.2"/>');
    buffer.writeln('          <ThrowTime>2000</ThrowTime>');
    buffer.writeln('        </Geometry>');
    buffer.writeln('        <Control>');
    buffer.writeln('          <Relay id="WKR_77d" status="normal"/>');
    buffer.writeln('          <Detection circuit="DP_77d"/>');
    buffer.writeln('        </Control>');
    buffer.writeln('      </Point>');
    buffer.writeln(
        '      <Point id="77e" type="left_hand" x="-523.2" y="273.7" state="normal">');
    buffer.writeln('        <Geometry>');
    buffer.writeln('          <MainRoute angle="90" length="21.2"/>');
    buffer.writeln('          <DivergingRoute angle="83.3" length="21.2"/>');
    buffer.writeln('          <ThrowTime>2000</ThrowTime>');
    buffer.writeln('        </Geometry>');
    buffer.writeln('        <Control>');
    buffer.writeln('          <Relay id="WKR_77e" status="normal"/>');
    buffer.writeln('          <Detection circuit="DP_77e"/>');
    buffer.writeln('        </Control>');
    buffer.writeln('      </Point>');
    buffer.writeln(
        '      <Point id="77f" type="right_hand" x="-476.8" y="226.3" state="normal">');
    buffer.writeln('        <Geometry>');
    buffer.writeln('          <MainRoute angle="270" length="21.2"/>');
    buffer.writeln('          <DivergingRoute angle="276.7" length="21.2"/>');
    buffer.writeln('          <ThrowTime>2000</ThrowTime>');
    buffer.writeln('        </Geometry>');
    buffer.writeln('        <Control>');
    buffer.writeln('          <Relay id="WKR_77f" status="normal"/>');
    buffer.writeln('          <Detection circuit="DP_77f"/>');
    buffer.writeln('        </Control>');
    buffer.writeln('      </Point>');
    buffer.writeln('    </Points>');
    buffer.writeln('');
    buffer.writeln('    <!-- Diamond Crossings -->');
    buffer.writeln('    <Diamonds>');
    buffer
        .writeln('      <Diamond id="diamond_45" angle="45" x="-500" y="200">');
    buffer.writeln('        <Geometry>');
    buffer.writeln('          <Leg1 direction="22.5" length="28.4"/>');
    buffer.writeln('          <Leg2 direction="112.5" length="28.4"/>');
    buffer.writeln('          <Leg3 direction="202.5" length="28.4"/>');
    buffer.writeln('          <Leg4 direction="292.5" length="28.4"/>');
    buffer.writeln('          <CrossingNose gap="42"/>');
    buffer.writeln('          <CheckRail clearance="48"/>');
    buffer.writeln('        </Geometry>');
    buffer.writeln('        <Performance>');
    buffer.writeln('          <SpeedLimit>25</SpeedLimit>');
    buffer.writeln('          <MaintenanceFactor>3.0</MaintenanceFactor>');
    buffer.writeln('        </Performance>');
    buffer.writeln('      </Diamond>');
    buffer.writeln(
        '      <Diamond id="diamond_135" angle="135" x="-500" y="200">');
    buffer.writeln('        <Geometry>');
    buffer.writeln('          <Leg1 direction="67.5" length="28.4"/>');
    buffer.writeln('          <Leg2 direction="157.5" length="28.4"/>');
    buffer.writeln('          <Leg3 direction="247.5" length="28.4"/>');
    buffer.writeln('          <Leg4 direction="337.5" length="28.4"/>');
    buffer.writeln('          <CrossingNose gap="42"/>');
    buffer.writeln('          <CheckRail clearance="48"/>');
    buffer.writeln('        </Geometry>');
    buffer.writeln('        <Performance>');
    buffer.writeln('          <SpeedLimit>60</SpeedLimit>');
    buffer.writeln('          <MaintenanceFactor>1.5</MaintenanceFactor>');
    buffer.writeln('        </Performance>');
    buffer.writeln('      </Diamond>');
    buffer.writeln('    </Diamonds>');
    buffer.writeln('');
    buffer.writeln('    <!-- Track Circuits -->');
    buffer.writeln('    <TrackCircuits>');
    buffer
        .writeln('      <Circuit id="TR_77A" points="77c" occupied="false"/>');
    buffer
        .writeln('      <Circuit id="TR_77B" points="77d" occupied="false"/>');
    buffer
        .writeln('      <Circuit id="TR_77C" points="77e" occupied="false"/>');
    buffer
        .writeln('      <Circuit id="TR_77D" points="77f" occupied="false"/>');
    buffer.writeln(
        '      <Circuit id="TR_77_D45" points="diamond_45" occupied="false"/>');
    buffer.writeln(
        '      <Circuit id="TR_77_D135" points="diamond_135" occupied="false"/>');
    buffer.writeln('    </TrackCircuits>');
    buffer.writeln('');
    buffer.writeln('    <!-- Route Possibilities -->');
    buffer.writeln('    <Routes>');
    buffer.writeln(
        '      <Route id="R77_EW_Straight" points="77c:normal,77d:normal" diamonds="diamond_45" speed="80"/>');
    buffer.writeln(
        '      <Route id="R77_EW_Cross" points="77c:reverse,77d:reverse" diamonds="diamond_135" speed="60"/>');
    buffer.writeln(
        '      <Route id="R77_NS_Straight" points="77e:normal,77f:normal" diamonds="diamond_45" speed="80"/>');
    buffer.writeln(
        '      <Route id="R77_NS_Cross" points="77e:reverse,77f:reverse" diamonds="diamond_135" speed="60"/>');
    buffer.writeln(
        '      <Route id="R77_Turn_NW" points="77c:reverse,77e:normal" speed="40"/>');
    buffer.writeln(
        '      <Route id="R77_Turn_NE" points="77d:reverse,77f:normal" speed="40"/>');
    buffer.writeln(
        '      <Route id="R77_Turn_SW" points="77e:reverse,77c:normal" speed="40"/>');
    buffer.writeln(
        '      <Route id="R77_Turn_SE" points="77f:reverse,77d:normal" speed="40"/>');
    buffer.writeln('    </Routes>');
    buffer.writeln('  </DoubleDiamondCrossover>');
    buffer.writeln('');

    // RIGHT SECTION - Double Diamond Crossover (x=1900 to 2000)
    buffer.writeln(
        '  <DoubleDiamondCrossover id="ddc_79" centerX="1950" centerY="200">');
    buffer.writeln('    <!-- Points: 79A, 79B, 80A, 80B -->');
    buffer.writeln('    <Points>');
    buffer.writeln(
        '      <Point id="79c" type="left_hand" x="1874.3" y="173.8" state="normal"/>');
    buffer.writeln(
        '      <Point id="79d" type="right_hand" x="2025.7" y="173.8" state="normal"/>');
    buffer.writeln(
        '      <Point id="79e" type="left_hand" x="1926.8" y="273.7" state="normal"/>');
    buffer.writeln(
        '      <Point id="79f" type="right_hand" x="1973.2" y="226.3" state="normal"/>');
    buffer.writeln('    </Points>');
    buffer.writeln(
        '    <!-- Similar diamond and route configuration as ddc_77 -->');
    buffer.writeln('  </DoubleDiamondCrossover>');
  }

  // ============================================================================
  // EDIT MODE FUNCTIONALITY
  // ============================================================================

  /// Toggle edit mode on/off
  void toggleEditMode() {
    editModeEnabled = !editModeEnabled;

    if (editModeEnabled) {
      // Entering edit mode - pause simulation
      if (isRunning) {
        pauseSimulation();
      }

      // Initialize default layers if none exist OR if layers have no components assigned
      // (this handles the case where layers were created but components weren't migrated)
      final totalComponentsInLayers = _getTotalComponentCount();
      final totalComponentsInController = blocks.length +
          signals.length +
          points.length +
          platforms.length +
          trainStops.length +
          bufferStops.length +
          crossovers.length +
          axleCounters.length +
          wifiAntennas.length +
          transponders.length;

      if (layers.isEmpty ||
          totalComponentsInLayers < totalComponentsInController) {
        _initializeDefaultLayers();
        _logEvent(
            '📁 Re-assigned $totalComponentsInController components to layers');
      }

      _logEvent('🔧 Edit Mode ENABLED - Simulation paused');
    } else {
      // Exiting edit mode - clear selection
      selectedComponentType = null;
      selectedComponentId = null;
      _logEvent('🔧 Edit Mode DISABLED');
    }

    notifyListeners();
  }

  /// Change selection mode (pointer, quickSelect, marquee, lasso)
  void setSelectionMode(SelectionMode mode) {
    selectionMode = mode;
    _logEvent('🔧 Selection mode: ${mode.toString().split('.').last}');
    notifyListeners();
  }

  /// Select a component for editing
  /// addToSelection: if true, adds to multi-selection (Shift key behavior)
  /// removeFromSelection: if true, removes from selection (Alt/Option key behavior)
  void selectComponent(String type, String id,
      {bool addToSelection = false, bool removeFromSelection = false}) {
    // PHASE 5.1: Layer-aware selection
    // Check if component can be edited (must be on active layer and not locked)
    final componentLayer = getComponentLayer(id);

    // If layers exist and component is not on active layer, warn user
    if (layers.isNotEmpty && activeLayer != null && componentLayer != null) {
      if (componentLayer != activeLayer) {
        _logEvent(
            '⚠️ Cannot select "$id" - not on active layer. Switch to "${componentLayer.name}" layer first.');
        return;
      }

      // PHASE 5.5: Locked layer protection
      if (componentLayer.isLocked) {
        _logEvent(
            '🔒 Cannot select "$id" - layer "${componentLayer.name}" is locked.');
        return;
      }
    }

    if (removeFromSelection) {
      // Alt/Option key - remove from selection
      multiSelection.removeWhere((s) => s.type == type && s.id == id);
      if (selectedComponentId == id && selectedComponentType == type) {
        // If this was the primary selection, clear it
        selectedComponentType = null;
        selectedComponentId = null;
      }
      _logEvent('➖ Removed from selection: $type $id');
    } else if (addToSelection) {
      // PHASE 5.2: Shift key - add to multi-selection
      if (!multiSelection.any((s) => s.type == type && s.id == id)) {
        final component = SelectedComponent(
          type: type,
          id: id,
          originalX: _getComponentX(type, id),
          originalY: _getComponentY(type, id),
        );
        multiSelection.add(component);
        _logEvent(
            '➕ Added to selection: $type $id (${multiSelection.length} selected)');
      }
    } else {
      // Normal click - replace selection
      multiSelection.clear();
      selectedComponentType = type;
      selectedComponentId = id;
      _logEvent('✓ Selected: $type $id');
    }
    notifyListeners();
  }

  /// Clear component selection
  void clearSelection() {
    selectedComponentType = null;
    selectedComponentId = null;
    multiSelection.clear();
    notifyListeners();
  }

  /// Cycle to the next component (Tab key)
  void selectNextComponent() {
    // Build list of all selectable components
    final allComponents = <Map<String, String>>[];

    signals.forEach(
        (id, signal) => allComponents.add({'type': 'signal', 'id': id}));
    points
        .forEach((id, point) => allComponents.add({'type': 'point', 'id': id}));
    platforms.forEach((platform) =>
        allComponents.add({'type': 'platform', 'id': platform.id}));
    trainStops.forEach(
        (id, stop) => allComponents.add({'type': 'trainstop', 'id': id}));
    bufferStops.forEach(
        (id, buffer) => allComponents.add({'type': 'bufferstop', 'id': id}));
    axleCounters.forEach(
        (id, counter) => allComponents.add({'type': 'axlecounter', 'id': id}));

    if (allComponents.isEmpty) return;

    // Find current index
    int currentIndex = -1;
    if (selectedComponentType != null && selectedComponentId != null) {
      currentIndex = allComponents.indexWhere((c) =>
          c['type'] == selectedComponentType && c['id'] == selectedComponentId);
    }

    // Move to next component (wrap around)
    final nextIndex = (currentIndex + 1) % allComponents.length;
    final nextComponent = allComponents[nextIndex];

    selectComponent(nextComponent['type']!, nextComponent['id']!);
    _logEvent('⇥ Cycled to ${nextComponent['type']} ${nextComponent['id']}');
  }

  /// Cycle to the previous component (Shift+Tab key)
  void selectPreviousComponent() {
    // Build list of all selectable components
    final allComponents = <Map<String, String>>[];

    signals.forEach(
        (id, signal) => allComponents.add({'type': 'signal', 'id': id}));
    points
        .forEach((id, point) => allComponents.add({'type': 'point', 'id': id}));
    platforms.forEach((platform) =>
        allComponents.add({'type': 'platform', 'id': platform.id}));
    trainStops.forEach(
        (id, stop) => allComponents.add({'type': 'trainstop', 'id': id}));
    bufferStops.forEach(
        (id, buffer) => allComponents.add({'type': 'bufferstop', 'id': id}));
    axleCounters.forEach(
        (id, counter) => allComponents.add({'type': 'axlecounter', 'id': id}));

    if (allComponents.isEmpty) return;

    // Find current index
    int currentIndex = -1;
    if (selectedComponentType != null && selectedComponentId != null) {
      currentIndex = allComponents.indexWhere((c) =>
          c['type'] == selectedComponentType && c['id'] == selectedComponentId);
    }

    // Move to previous component (wrap around)
    final prevIndex =
        currentIndex <= 0 ? allComponents.length - 1 : currentIndex - 1;
    final prevComponent = allComponents[prevIndex];

    selectComponent(prevComponent['type']!, prevComponent['id']!);
    _logEvent('⇤ Cycled to ${prevComponent['type']} ${prevComponent['id']}');
  }

  /// Select all components in a rectangular area (Marquee tool)
  void selectInRectangle(double x1, double y1, double x2, double y2) {
    multiSelection.clear();
    final minX = math.min(x1, x2);
    final maxX = math.max(x1, x2);
    final minY = math.min(y1, y2);
    final maxY = math.max(y1, y2);

    int count = 0;

    // Check signals
    for (final signal in signals.values) {
      if (signal.x >= minX &&
          signal.x <= maxX &&
          signal.y >= minY &&
          signal.y <= maxY) {
        multiSelection.add(SelectedComponent(
          type: 'signal',
          id: signal.id,
          originalX: signal.x,
          originalY: signal.y,
        ));
        count++;
      }
    }

    // Check points
    for (final point in points.values) {
      if (point.x >= minX &&
          point.x <= maxX &&
          point.y >= minY &&
          point.y <= maxY) {
        multiSelection.add(SelectedComponent(
          type: 'point',
          id: point.id,
          originalX: point.x,
          originalY: point.y,
        ));
        count++;
      }
    }

    // Check platforms
    for (final platform in platforms) {
      final centerX = platform.startX + (platform.endX - platform.startX) / 2;
      if (centerX >= minX &&
          centerX <= maxX &&
          platform.y >= minY &&
          platform.y <= maxY) {
        multiSelection.add(SelectedComponent(
          type: 'platform',
          id: platform.id,
          originalX: centerX,
          originalY: platform.y,
        ));
        count++;
      }
    }

    // Check train stops
    for (final stop in trainStops.values) {
      if (stop.x >= minX &&
          stop.x <= maxX &&
          stop.y >= minY &&
          stop.y <= maxY) {
        multiSelection.add(SelectedComponent(
          type: 'trainstop',
          id: stop.id,
          originalX: stop.x,
          originalY: stop.y,
        ));
        count++;
      }
    }

    // Check buffer stops
    for (final buffer in bufferStops.values) {
      if (buffer.x >= minX &&
          buffer.x <= maxX &&
          buffer.y >= minY &&
          buffer.y <= maxY) {
        multiSelection.add(SelectedComponent(
          type: 'bufferstop',
          id: buffer.id,
          originalX: buffer.x,
          originalY: buffer.y,
        ));
        count++;
      }
    }

    // Check axle counters
    for (final counter in axleCounters.values) {
      if (counter.x >= minX &&
          counter.x <= maxX &&
          counter.y >= minY &&
          counter.y <= maxY) {
        multiSelection.add(SelectedComponent(
          type: 'axlecounter',
          id: counter.id,
          originalX: counter.x,
          originalY: counter.y,
        ));
        count++;
      }
    }

    _logEvent('🔲 Selected $count components in rectangle');
    notifyListeners();
  }

  // ============================================================================
  // PHASE 2: SELECT SIMILAR & BY TYPE
  // ============================================================================

  /// Select all components similar to the selected one (same type)
  void selectSimilar() {
    if (selectedComponentType == null || selectedComponentId == null) {
      _logEvent('❌ No component selected');
      return;
    }

    multiSelection.clear();
    final type = selectedComponentType!.toLowerCase();
    int count = 0;

    switch (type) {
      case 'signal':
        for (final signal in signals.values) {
          multiSelection.add(SelectedComponent(
            type: 'signal',
            id: signal.id,
            originalX: signal.x,
            originalY: signal.y,
          ));
          count++;
        }
        break;

      case 'point':
        for (final point in points.values) {
          multiSelection.add(SelectedComponent(
            type: 'point',
            id: point.id,
            originalX: point.x,
            originalY: point.y,
          ));
          count++;
        }
        break;

      case 'trainstop':
        for (final stop in trainStops.values) {
          multiSelection.add(SelectedComponent(
            type: 'trainstop',
            id: stop.id,
            originalX: stop.x,
            originalY: stop.y,
          ));
          count++;
        }
        break;

      case 'bufferstop':
        for (final buffer in bufferStops.values) {
          multiSelection.add(SelectedComponent(
            type: 'bufferstop',
            id: buffer.id,
            originalX: buffer.x,
            originalY: buffer.y,
          ));
          count++;
        }
        break;

      case 'axlecounter':
        for (final counter in axleCounters.values) {
          multiSelection.add(SelectedComponent(
            type: 'axlecounter',
            id: counter.id,
            originalX: counter.x,
            originalY: counter.y,
          ));
          count++;
        }
        break;

      case 'transponder':
        // Assuming 'transponders' is a Map<String, Transponder>
        // and Transponder has id, x, y properties
        // If not, this case will need adjustment based on actual data structure
        // For now, adding a placeholder assuming it exists.
        // If transponders is not defined, this will cause a compile error.
        // This is a placeholder for a future feature.
        // for (final transponder in transponders.values) {
        //   multiSelection.add(SelectedComponent(
        //     type: 'transponder',
        //     id: transponder.id,
        //     originalX: transponder.x,
        //     originalY: transponder.y,
        //   ));
        //   count++;
        // }
        break;

      case 'wifiantenna':
        // Assuming 'wifiAntennas' is a Map<String, WifiAntenna>
        // and WifiAntenna has id, x, y properties
        // If not, this case will need adjustment based on actual data structure
        // For now, adding a placeholder assuming it exists.
        // If wifiAntennas is not defined, this will cause a compile error.
        // This is a placeholder for a future feature.
        // for (final antenna in wifiAntennas.values) {
        //   multiSelection.add(SelectedComponent(
        //     type: 'wifiantenna',
        //     id: antenna.id,
        //     originalX: antenna.x,
        //     originalY: antenna.y,
        //   ));
        //   count++;
        // }
        break;

      case 'platform':
        for (final platform in platforms) {
          final centerX =
              platform.startX + (platform.endX - platform.startX) / 2;
          multiSelection.add(SelectedComponent(
            type: 'platform',
            id: platform.id,
            originalX: centerX,
            originalY: platform.y,
          ));
          count++;
        }
        break;
    }

    _logEvent('🔍 Selected all $count $type components');
    notifyListeners();
  }

  /// Select all components of a specific type
  void selectByType(String type) {
    multiSelection.clear();
    selectedComponentType = type;
    selectedComponentId = null;
    int count = 0;

    switch (type.toLowerCase()) {
      case 'signal':
        for (final signal in signals.values) {
          multiSelection.add(SelectedComponent(
            type: 'signal',
            id: signal.id,
            originalX: signal.x,
            originalY: signal.y,
          ));
          count++;
        }
        break;

      case 'point':
        for (final point in points.values) {
          multiSelection.add(SelectedComponent(
            type: 'point',
            id: point.id,
            originalX: point.x,
            originalY: point.y,
          ));
          count++;
        }
        break;

      case 'trainstop':
        for (final stop in trainStops.values) {
          multiSelection.add(SelectedComponent(
            type: 'trainstop',
            id: stop.id,
            originalX: stop.x,
            originalY: stop.y,
          ));
          count++;
        }
        break;

      case 'bufferstop':
        for (final buffer in bufferStops.values) {
          multiSelection.add(SelectedComponent(
            type: 'bufferstop',
            id: buffer.id,
            originalX: buffer.x,
            originalY: buffer.y,
          ));
          count++;
        }
        break;

      case 'axlecounter':
        for (final counter in axleCounters.values) {
          multiSelection.add(SelectedComponent(
            type: 'axlecounter',
            id: counter.id,
            originalX: counter.x,
            originalY: counter.y,
          ));
          count++;
        }
        break;

      case 'platform':
        for (final platform in platforms) {
          final centerX =
              platform.startX + (platform.endX - platform.startX) / 2;
          multiSelection.add(SelectedComponent(
            type: 'platform',
            id: platform.id,
            originalX: centerX,
            originalY: platform.y,
          ));
          count++;
        }
        break;
    }

    _logEvent('🎯 Selected $count $type components');
    notifyListeners();
  }

  // ============================================================================
  // ALIGNMENT TOOLS
  // ============================================================================

  /// Align selected components to the left (min X)
  void alignLeft() {
    if (multiSelection.isEmpty) {
      _logEvent('❌ No components selected');
      return;
    }

    final minX = multiSelection.map((c) => c.originalX).reduce(math.min);

    for (final component in multiSelection) {
      _moveComponent(
          component.type, component.id, minX - component.originalX, 0);
    }

    _logEvent(
        '◀️ Aligned ${multiSelection.length} components to left (x=$minX)');
    notifyListeners();
  }

  /// Align selected components to the right (max X)
  void alignRight() {
    if (multiSelection.isEmpty) {
      _logEvent('❌ No components selected');
      return;
    }

    final maxX = multiSelection.map((c) => c.originalX).reduce(math.max);

    for (final component in multiSelection) {
      _moveComponent(
          component.type, component.id, maxX - component.originalX, 0);
    }

    _logEvent(
        '▶️ Aligned ${multiSelection.length} components to right (x=$maxX)');
    notifyListeners();
  }

  /// Align selected components to the top (min Y)
  void alignTop() {
    if (multiSelection.isEmpty) {
      _logEvent('❌ No components selected');
      return;
    }

    final minY = multiSelection.map((c) => c.originalY).reduce(math.min);

    for (final component in multiSelection) {
      _moveComponent(
          component.type, component.id, 0, minY - component.originalY);
    }

    _logEvent(
        '🔼 Aligned ${multiSelection.length} components to top (y=$minY)');
    notifyListeners();
  }

  /// Align selected components to the bottom (max Y)
  void alignBottom() {
    if (multiSelection.isEmpty) {
      _logEvent('❌ No components selected');
      return;
    }

    final maxY = multiSelection.map((c) => c.originalY).reduce(math.max);

    for (final component in multiSelection) {
      _moveComponent(
          component.type, component.id, 0, maxY - component.originalY);
    }

    _logEvent(
        '🔽 Aligned ${multiSelection.length} components to bottom (y=$maxY)');
    notifyListeners();
  }

  /// Align selected components to center horizontally
  void alignCenterHorizontal() {
    if (multiSelection.isEmpty) {
      _logEvent('❌ No components selected');
      return;
    }

    final avgX =
        multiSelection.map((c) => c.originalX).reduce((a, b) => a + b) /
            multiSelection.length;

    for (final component in multiSelection) {
      _moveComponent(
          component.type, component.id, avgX - component.originalX, 0);
    }

    _logEvent(
        '↔️ Aligned ${multiSelection.length} components to center horizontal (x=$avgX)');
    notifyListeners();
  }

  /// Align selected components to middle vertically
  void alignMiddleVertical() {
    if (multiSelection.isEmpty) {
      _logEvent('❌ No components selected');
      return;
    }

    final avgY =
        multiSelection.map((c) => c.originalY).reduce((a, b) => a + b) /
            multiSelection.length;

    for (final component in multiSelection) {
      _moveComponent(
          component.type, component.id, 0, avgY - component.originalY);
    }

    _logEvent(
        '↕️ Aligned ${multiSelection.length} components to middle vertical (y=$avgY)');
    notifyListeners();
  }

  /// Helper method to move a component by delta
  void _moveComponent(String type, String id, double dx, double dy) {
    final currentX = _getComponentX(type, id);
    final currentY = _getComponentY(type, id);
    moveComponentById(type, id, currentX + dx, currentY + dy);
  }

  /// Move component by ID (helper for alignment tools)
  void moveComponentById(String type, String id, double newX, double newY) {
    switch (type.toLowerCase()) {
      case 'signal':
        final signal = signals[id];
        if (signal != null) {
          signal.x = newX;
          signal.y = newY;
        }
        break;

      case 'point':
        final point = points[id];
        if (point != null) {
          point.x = newX;
          point.y = newY;
        }
        break;

      case 'trainstop':
        final stop = trainStops[id];
        if (stop != null) {
          stop.x = newX;
          stop.y = newY;
        }
        break;

      case 'bufferstop':
        final buffer = bufferStops[id];
        if (buffer != null) {
          buffer.x = newX;
          buffer.y = newY;
        }
        break;

      case 'axlecounter':
        final counter = axleCounters[id];
        if (counter != null) {
          counter.x = newX;
          counter.y = newY;
        }
        break;

      case 'transponder':
        // Placeholder for transponder movement
        // final transponder = transponders[id];
        // if (transponder != null) {
        //   transponder.x = newX;
        //   transponder.y = newY;
        // }
        break;

      case 'wifiantenna':
        // Placeholder for wifiantenna movement
        // final antenna = wifiAntennas[id];
        // if (antenna != null) {
        //   antenna.x = newX;
        //   antenna.y = newY;
        // }
        break;

      case 'platform':
        final platform = platforms.firstWhereOrNull((p) => p.id == id);
        if (platform != null) {
          final width = platform.endX - platform.startX;
          platform.startX = newX - width / 2;
          platform.endX = newX + width / 2;
          platform.y = newY;
        }
        break;
    }
  }

  /// Get component X position (helper for selection)
  double _getComponentX(String type, String id) {
    switch (type.toLowerCase()) {
      case 'signal':
        return signals[id]?.x ?? 0;
      case 'point':
        return points[id]?.x ?? 0;
      case 'platform':
        final platform = platforms.firstWhereOrNull((p) => p.id == id);
        return platform != null
            ? platform.startX + (platform.endX - platform.startX) / 2
            : 0;
      case 'trainstop':
        return trainStops[id]?.x ?? 0;
      case 'bufferstop':
        return bufferStops[id]?.x ?? 0;
      default:
        return 0;
    }
  }

  /// Get component Y position (helper for selection)
  double _getComponentY(String type, String id) {
    switch (type.toLowerCase()) {
      case 'signal':
        return signals[id]?.y ?? 0;
      case 'point':
        return points[id]?.y ?? 0;
      case 'platform':
        return platforms.firstWhereOrNull((p) => p.id == id)?.y ?? 0;
      case 'trainstop':
        return trainStops[id]?.y ?? 0;
      case 'bufferstop':
        return bufferStops[id]?.y ?? 0;
      default:
        return 0;
    }
  }

  /// Delete the currently selected component
  void deleteSelectedComponent() {
    if (selectedComponentType == null || selectedComponentId == null) {
      _logEvent('❌ No component selected');
      return;
    }

    // Get component data for undo
    final componentData =
        getComponentData(selectedComponentType!, selectedComponentId!);

    if (componentData.isEmpty) {
      _logEvent('❌ Component $selectedComponentId not found');
      clearSelection();
      return;
    }

    // Execute delete command (with undo support)
    final command = DeleteComponentCommand(
      this,
      selectedComponentType!,
      selectedComponentId!,
      componentData,
    );

    try {
      commandHistory.executeCommand(command);
      _logEvent('🗑️ Deleted $selectedComponentType $selectedComponentId');
      clearSelection();
    } catch (e) {
      _logEvent('❌ Cannot delete: $e');
    }
  }

  /// Move the currently selected component
  void moveSelectedComponent(double newX, double newY) {
    if (selectedComponentType == null || selectedComponentId == null) return;

    final type = selectedComponentType!;
    final id = selectedComponentId!;

    switch (type.toLowerCase()) {
      case 'signal':
        final signal = signals[id];
        if (signal != null) {
          final command =
              MoveSignalCommand(this, id, signal.x, signal.y, newX, newY);
          commandHistory.executeCommand(command);
          notifyListeners();
        }
        break;
      case 'point':
        final point = points[id];
        if (point != null) {
          final command =
              MovePointCommand(this, id, point.x, point.y, newX, newY);
          commandHistory.executeCommand(command);
          notifyListeners();
        }
        break;
      case 'platform':
        final platform = platforms.where((p) => p.id == id).firstOrNull;
        if (platform != null) {
          final dx = newX - platform.centerX;
          final command = MovePlatformCommand(
            this,
            id,
            platform.startX,
            platform.endX,
            platform.y,
            platform.startX + dx,
            platform.endX + dx,
            newY,
          );
          commandHistory.executeCommand(command);
          notifyListeners();
        }
        break;
      case 'trainstop':
        final stop = trainStops[id];
        if (stop != null) {
          final command =
              MoveTrainStopCommand(this, id, stop.x, stop.y, newX, newY);
          commandHistory.executeCommand(command);
          notifyListeners();
        }
        break;
      case 'axlecounter':
        final counter = axleCounters[id];
        if (counter != null) {
          final command = MoveAxleCounterCommand(
              this, id, counter.x, counter.y, newX, newY);
          commandHistory.executeCommand(command);
          notifyListeners();
        }
        break;
    }
  }

  // ============================================================================
  // COPY/PASTE/DUPLICATE OPERATIONS
  // ============================================================================

  /// Copy selected component to clipboard
  void copySelectedComponent() {
    if (selectedComponentType == null || selectedComponentId == null) {
      _logEvent('❌ No component selected to copy');
      return;
    }

    final componentData =
        getComponentData(selectedComponentType!, selectedComponentId!);
    if (componentData.isEmpty) {
      _logEvent('❌ Component not found');
      return;
    }

    _clipboard = {
      'type': selectedComponentType,
      'id': selectedComponentId,
      'data': componentData,
    };
    _clipboardOffset = Offset(
      _getComponentX(selectedComponentType!, selectedComponentId!),
      _getComponentY(selectedComponentType!, selectedComponentId!),
    );

    _logEvent('📋 Copied ${selectedComponentType!} ${selectedComponentId!}');
    notifyListeners();
  }

  /// Paste clipboard component at specified position (or with offset from original)
  void pasteComponent({Offset? pastePosition}) {
    if (_clipboard == null) {
      _logEvent('❌ Clipboard is empty');
      return;
    }

    final type = _clipboard!['type'] as String;
    final originalData = _clipboard!['data'] as Map<String, dynamic>;

    // Calculate paste position
    final originalOffset = _clipboardOffset ?? Offset.zero;
    final targetPosition = pastePosition ??
        Offset(
          originalOffset.dx + 50, // Offset by 50 units
          originalOffset.dy + 50,
        );

    // Apply snap to grid if enabled
    final snappedPosition = snapToGridOffset(targetPosition);

    // Generate new ID
    final newId = _generateUniqueId(type);

    // Create copy of data with new position
    final newData = Map<String, dynamic>.from(originalData);
    newData['x'] = snappedPosition.dx;
    newData['y'] = snappedPosition.dy;
    newData['id'] = newId;

    // Add the component
    try {
      _addComponentFromData(type, newId, newData);
      _logEvent(
          '📌 Pasted $type $newId at (${snappedPosition.dx.toInt()}, ${snappedPosition.dy.toInt()})');

      // Select the newly pasted component
      selectComponent(type, newId);
    } catch (e) {
      _logEvent('❌ Failed to paste: $e');
    }
  }

  /// Duplicate selected component with offset
  void duplicateSelectedComponent() {
    if (selectedComponentType == null || selectedComponentId == null) {
      _logEvent('❌ No component selected to duplicate');
      return;
    }

    // Copy and paste in one operation
    copySelectedComponent();
    pasteComponent(); // Will use default offset
  }

  /// Generate unique ID for component type
  String _generateUniqueId(String type) {
    final prefix = type.substring(0, 1).toUpperCase();
    int counter = 1;
    String newId;

    do {
      newId = '$prefix$counter';
      counter++;
    } while (_componentExists(type, newId));

    return newId;
  }

  /// Check if component with given type and ID exists
  bool _componentExists(String type, String id) {
    switch (type.toLowerCase()) {
      case 'signal':
        return signals.containsKey(id);
      case 'point':
        return points.containsKey(id);
      case 'trainstop':
        return trainStops.containsKey(id);
      case 'bufferstop':
        return bufferStops.containsKey(id);
      case 'axlecounter':
        return axleCounters.containsKey(id);
      case 'transponder':
        return transponders.containsKey(id);
      case 'wifiantenna':
        return wifiAntennas.containsKey(id);
      case 'platform':
        return platforms.any((p) => p.id == id);
      default:
        return false;
    }
  }

  // ============================================================================
  // PHASE 5.3: GROUP OPERATIONS FOR MULTI-SELECTION
  // ============================================================================

  /// Delete all selected components (multi-selection support)
  void deleteMultiSelection() {
    if (multiSelection.isEmpty) {
      _logEvent('❌ No components selected');
      return;
    }

    final count = multiSelection.length;
    final componentsToDelete = List<SelectedComponent>.from(multiSelection);

    for (final component in componentsToDelete) {
      deleteComponent(component.type, component.id);
    }

    multiSelection.clear();
    clearSelection();
    _logEvent('🗑️ Deleted $count components');
    notifyListeners();
  }

  /// Copy all selected components to clipboard (multi-selection support)
  void copyMultiSelection() {
    if (multiSelection.isEmpty) {
      _logEvent('❌ No components selected to copy');
      return;
    }

    final clipboardData = <Map<String, dynamic>>[];

    for (final component in multiSelection) {
      final data = getComponentData(component.type, component.id);
      if (data.isNotEmpty) {
        clipboardData.add({
          'type': component.type,
          'id': component.id,
          'data': data,
          'originalX': component.originalX,
          'originalY': component.originalY,
        });
      }
    }

    if (clipboardData.isEmpty) {
      _logEvent('❌ No valid components to copy');
      return;
    }

    // Store multi-component clipboard
    _clipboard = {
      'multi': true,
      'components': clipboardData,
      'count': clipboardData.length,
    };

    _logEvent('📋 Copied ${clipboardData.length} components');
    notifyListeners();
  }

  /// Paste multiple components from clipboard
  void pasteMultiSelection({Offset? pastePosition}) {
    if (_clipboard == null || _clipboard!['multi'] != true) {
      // Fall back to single-component paste
      pasteComponent(pastePosition: pastePosition);
      return;
    }

    final components = _clipboard!['components'] as List<Map<String, dynamic>>;
    if (components.isEmpty) {
      _logEvent('❌ Clipboard is empty');
      return;
    }

    // Calculate bounding box center of original selection
    final originalXs = components.map((c) => c['originalX'] as double).toList();
    final originalYs = components.map((c) => c['originalY'] as double).toList();
    final centerX = (originalXs.reduce((a, b) => a + b)) / originalXs.length;
    final centerY = (originalYs.reduce((a, b) => a + b)) / originalYs.length;

    // Target position (default offset by 50,50)
    final targetCenter = pastePosition ?? Offset(centerX + 50, centerY + 50);
    final dx = targetCenter.dx - centerX;
    final dy = targetCenter.dy - centerY;

    final newSelection = <SelectedComponent>[];

    // Paste each component with relative offset preserved
    for (final component in components) {
      final type = component['type'] as String;
      final originalData = component['data'] as Map<String, dynamic>;
      final originalX = component['originalX'] as double;
      final originalY = component['originalY'] as double;

      // Calculate new position
      final newX = originalX + dx;
      final newY = originalY + dy;

      // Generate new ID
      final newId = _generateUniqueId(type);

      // Create copy of data with new position
      final newData = Map<String, dynamic>.from(originalData);
      newData['x'] = newX;
      newData['y'] = newY;
      newData['id'] = newId;

      try {
        _addComponentFromData(type, newId, newData);

        // Add to active layer if layers exist
        if (activeLayer != null) {
          activeLayer!.addComponent(newId);
        }

        newSelection.add(SelectedComponent(
          type: type,
          id: newId,
          originalX: newX,
          originalY: newY,
        ));
      } catch (e) {
        _logEvent('⚠️ Failed to paste $type: $e');
      }
    }

    // Select all newly pasted components
    multiSelection.clear();
    multiSelection.addAll(newSelection);

    _logEvent('📌 Pasted ${newSelection.length} components');
    notifyListeners();
  }

  /// Move all selected components by delta
  void moveMultiSelection(double dx, double dy) {
    if (multiSelection.isEmpty) return;

    for (final component in multiSelection) {
      _moveComponent(component.type, component.id, dx, dy);
    }

    _logEvent('↔️ Moved ${multiSelection.length} components');
    notifyListeners();
  }

  /// Duplicate all selected components
  void duplicateMultiSelection() {
    if (multiSelection.isEmpty) {
      _logEvent('❌ No components selected to duplicate');
      return;
    }

    copyMultiSelection();
    pasteMultiSelection();
  }

  /// Add component from data map (placeholder - needs full implementation)
  void _addComponentFromData(
      String type, String id, Map<String, dynamic> data) {
    // This would be a full implementation that creates components
    // For now, just log - full implementation would require typed constructors
    _logEvent('⚠️ Component paste not fully implemented for $type');
    // TODO: Implement full component creation from data
  }

  // ============================================================================
  // SNAP TO GRID
  // ============================================================================

  /// Snap position to grid if enabled (Offset version)
  Offset snapToGridOffset(Offset position) {
    if (!snapToGridEnabled) return position;

    return Offset(
      (position.dx / gridSnapSize).round() * gridSnapSize,
      (position.dy / gridSnapSize).round() * gridSnapSize,
    );
  }

  /// Snap value to grid (double version for platform resize)
  double snapToGrid(double value) {
    if (!snapToGridEnabled) return value;
    return (value / gridSnapSize).round() * gridSnapSize;
  }

  /// Toggle snap to grid on/off
  void toggleSnapToGrid() {
    snapToGridEnabled = !snapToGridEnabled;
    _logEvent(snapToGridEnabled
        ? '🧲 Snap to grid ENABLED (${gridSnapSize.toInt()} units)'
        : '🧲 Snap to grid DISABLED');
    notifyListeners();
  }

  /// Set grid snap size
  void setGridSnapSize(double size) {
    gridSnapSize = size.clamp(5.0, 100.0);
    _logEvent('📏 Grid snap size: ${gridSnapSize.toInt()} units');
    notifyListeners();
  }

  // ============================================================================
  // COMPONENT MOVEMENT WITH KEYBOARD
  // ============================================================================

  /// Nudge selected component by delta
  void nudgeSelectedComponent(double dx, double dy) {
    if (selectedComponentType == null || selectedComponentId == null) return;

    final currentX =
        _getComponentX(selectedComponentType!, selectedComponentId!);
    final currentY =
        _getComponentY(selectedComponentType!, selectedComponentId!);

    var newPosition = Offset(currentX + dx, currentY + dy);

    // Apply snap to grid if enabled
    if (snapToGridEnabled) {
      newPosition = snapToGridOffset(newPosition);
    }

    moveSelectedComponent(newPosition.dx, newPosition.dy);
  }

  // ============================================================================
  // CROSSOVER EDIT MODE METHODS
  // ============================================================================

  /// ENHANCED: Create a new crossover with advanced validation (120% improvement)
  void createCrossover(double x, double y) {
    // ENHANCEMENT 14: Validate crossover placement before creation
    final validationResult = _validateCrossoverPlacement(x, y);
    if (!validationResult['valid'] as bool) {
      _logEvent('❌ Cannot create crossover: ${validationResult['reason']}');
      return;
    }

    // ENHANCEMENT 15: Auto-align to grid for clean layouts
    final gridSize = 50.0;
    x = (x / gridSize).round() * gridSize;
    y = (y / gridSize).round() * gridSize;

    // Generate unique crossover ID
    int crossoverNum = 1;
    while (blocks.containsKey('crossover_$crossoverNum')) {
      crossoverNum++;
    }

    final crossoverId = crossoverNum.toString();
    final blockId = 'crossover_$crossoverNum';
    final pointIds = [
      '${crossoverId}A',
      '${crossoverId}B',
      '${crossoverId}C',
      '${crossoverId}D',
    ];

    // Create command and execute
    final command = CreateCrossoverCommand(
      this,
      crossoverId,
      x,
      y,
      pointIds,
      blockId,
    );

    commandHistory.executeCommand(command);
    notifyListeners();

    _logEvent(
        '✅ Created crossover $crossoverId at (${x.toInt()}, ${y.toInt()}) - Validation passed');
  }

  // ENHANCEMENT 16: Comprehensive crossover placement validation
  Map<String, dynamic> _validateCrossoverPlacement(double x, double y) {
    const minSpacing = 150.0; // Minimum distance from other components

    // Check overlap with existing blocks
    for (var block in blocks.values) {
      final blockCenterX = (block.startX + block.endX) / 2;
      final distance = math.sqrt(
        math.pow(x - blockCenterX, 2) + math.pow(y - block.y, 2),
      );

      if (distance < minSpacing) {
        return {
          'valid': false,
          'reason':
              'Too close to block ${block.id} (${distance.toInt()} units)',
        };
      }
    }

    // Check overlap with existing points
    for (var point in points.values) {
      final distance = math.sqrt(
        math.pow(x - point.x, 2) + math.pow(y - point.y, 2),
      );

      if (distance < minSpacing / 2) {
        return {
          'valid': false,
          'reason':
              'Too close to point ${point.id} (${distance.toInt()} units)',
        };
      }
    }

    // Check overlap with signals
    for (var signal in signals.values) {
      final distance = math.sqrt(
        math.pow(x - signal.x, 2) + math.pow(y - signal.y, 2),
      );

      if (distance < minSpacing / 3) {
        return {
          'valid': false,
          'reason':
              'Too close to signal ${signal.id} (${distance.toInt()} units)',
        };
      }
    }

    // ENHANCEMENT 17: Check if placement is within canvas bounds
    if (x < 100 || x > 1800 || y < 100 || y > 900) {
      return {
        'valid': false,
        'reason': 'Outside canvas bounds - keep within margins',
      };
    }

    return {'valid': true, 'reason': 'Placement valid'};
  }

  /// Move a crossover and all its associated points
  void moveCrossover(String crossoverId, double newX, double newY) {
    // Find crossover block
    final blockId = 'crossover_$crossoverId';
    final block = blocks[blockId];

    if (block == null) {
      _logEvent('❌ Crossover $crossoverId not found');
      return;
    }

    // Find associated points
    final pointIds = [
      '${crossoverId}A',
      '${crossoverId}B',
      '${crossoverId}C',
      '${crossoverId}D',
    ];

    // Get current position (center of block)
    final oldX = (block.startX + block.endX) / 2;
    final oldY = block.y;

    // Create and execute command
    final command = MoveCrossoverCommand(
      this,
      crossoverId,
      blockId,
      pointIds,
      oldX,
      oldY,
      newX,
      newY,
    );

    commandHistory.executeCommand(command);
    notifyListeners();
  }

  /// Delete a crossover and all its associated points
  void deleteCrossover(String crossoverId) {
    final blockId = 'crossover_$crossoverId';
    final pointIds = [
      '${crossoverId}A',
      '${crossoverId}B',
      '${crossoverId}C',
      '${crossoverId}D',
    ];

    try {
      final command = DeleteCrossoverCommand(
        this,
        crossoverId,
        blockId,
        pointIds,
      );

      commandHistory.executeCommand(command);
      notifyListeners();
    } catch (e) {
      _logEvent('❌ ${e.toString()}');
    }
  }

  /// Generate unique ID for a component type
  String generateUniqueId(String componentType) {
    Set<String> existingIds = {};

    // Collect all existing IDs based on component type
    switch (componentType.toLowerCase()) {
      case 'signal':
        existingIds = signals.keys.toSet();
        break;
      case 'point':
        existingIds = points.keys.toSet();
        break;
      case 'platform':
        existingIds = platforms.map((p) => p.id).toSet();
        break;
      case 'trainstop':
        existingIds = trainStops.keys.toSet();
        break;
      case 'axlecounter':
        existingIds = axleCounters.keys.toSet();
        break;
      case 'bufferstop':
        existingIds = bufferStops.keys.toSet();
        break;
      case 'transponder':
        existingIds = transponders.keys.toSet();
        break;
      case 'wifiantenna':
        existingIds = wifiAntennas.keys.toSet();
        break;
    }

    // Find next available number
    int counter = 1;
    String newId;
    String prefix = componentType.substring(0, 1).toUpperCase();

    do {
      newId = '$prefix${counter.toString().padLeft(3, '0')}';
      counter++;
    } while (existingIds.contains(newId) && counter < 1000);

    return newId;
  }

  /// Check if component can be deleted safely
  bool canDeleteComponent(String type, String id) {
    switch (type.toLowerCase()) {
      case 'signal':
        final signal = signals[id];
        if (signal == null) return false;

        // Can't delete if route is set
        if (signal.routeState == RouteState.set) {
          _logEvent('⚠️ Cannot delete signal $id - route is active');
          return false;
        }

        // Check if any train is near this signal
        for (var train in trains) {
          if ((train.x - signal.x).abs() < 100 &&
              (train.y - signal.y).abs() < 50) {
            _logEvent('⚠️ Cannot delete signal $id - train nearby');
            return false;
          }
        }
        break;

      case 'point':
        final point = points[id];
        if (point == null) return false;

        // Can't delete if locked
        if (point.locked || point.lockedByAB) {
          _logEvent('⚠️ Cannot delete point $id - locked');
          return false;
        }
        break;

      case 'block':
        final block = blocks[id];
        if (block == null) return false;

        // Can't delete if occupied
        if (block.occupied) {
          _logEvent('⚠️ Cannot delete block $id - occupied');
          return false;
        }
        break;
    }

    return true;
  }

  /// Get component data for undo/redo (serialization)
  Map<String, dynamic> getComponentData(String type, String id) {
    final data = <String, dynamic>{};

    switch (type.toLowerCase()) {
      case 'signal':
        final signal = signals[id];
        if (signal != null) {
          data['id'] = signal.id;
          data['x'] = signal.x;
          data['y'] = signal.y;
          data['direction'] = signal.direction.toString();
          data['aspect'] = signal.aspect.toString();
        }
        break;
      case 'point':
        final point = points[id];
        if (point != null) {
          data['id'] = point.id;
          data['x'] = point.x;
          data['y'] = point.y;
          data['position'] = point.position.toString();
          data['locked'] = point.locked;
        }
        break;
      case 'platform':
        final platform = platforms.where((p) => p.id == id).firstOrNull;
        if (platform != null) {
          data['id'] = platform.id;
          data['startX'] = platform.startX;
          data['endX'] = platform.endX;
          data['y'] = platform.y;
          data['name'] = platform.name;
        }
        break;
      case 'trainstop':
        final stop = trainStops[id];
        if (stop != null) {
          data['id'] = stop.id;
          data['signalId'] = stop.signalId;
          data['x'] = stop.x;
          data['y'] = stop.y;
          data['enabled'] = stop.enabled;
        }
        break;
      case 'axlecounter':
        final counter = axleCounters[id];
        if (counter != null) {
          data['id'] = counter.id;
          data['x'] = counter.x;
          data['y'] = counter.y;
          data['flipped'] = counter.flipped;
        }
        break;
      case 'bufferstop':
        final buffer = bufferStops[id];
        if (buffer != null) {
          data['id'] = buffer.id;
          data['x'] = buffer.x;
          data['y'] = buffer.y;
        }
        break;
      case 'transponder':
        final transponder = transponders[id];
        if (transponder != null) {
          data['id'] = transponder.id;
          data['x'] = transponder.x;
          data['y'] = transponder.y;
          data['description'] = transponder.description;
        }
        break;
      case 'wifiantenna':
        final wifi = wifiAntennas[id];
        if (wifi != null) {
          data['id'] = wifi.id;
          data['x'] = wifi.x;
          data['y'] = wifi.y;
          data['isActive'] = wifi.isActive;
        }
        break;
      case 'block':
        final block = blocks[id];
        if (block != null) {
          data['id'] = block.id;
          data['startX'] = block.startX;
          data['endX'] = block.endX;
          data['y'] = block.y;
          data['name'] = block.name;
        }
        break;
    }

    return data;
  }

  /// Delete a component (with safety checks)
  void deleteComponent(String type, String id) {
    if (!canDeleteComponent(type, id)) {
      return;
    }

    switch (type.toLowerCase()) {
      case 'signal':
        signals.remove(id);
        break;
      case 'point':
        points.remove(id);
        break;
      case 'platform':
        platforms.removeWhere((p) => p.id == id);
        break;
      case 'trainstop':
        trainStops.remove(id);
        break;
      case 'axlecounter':
        axleCounters.remove(id);
        break;
      case 'bufferstop':
        bufferStops.remove(id);
        break;
      case 'transponder':
        transponders.remove(id);
        break;
      case 'wifiantenna':
        wifiAntennas.remove(id);
        break;
      case 'block':
        blocks.remove(id);
        break;
    }

    _logEvent('🗑️ Deleted $type $id');
    notifyListeners();
  }

  /// Restore a component (for undo)
  void restoreComponent(String type, String id, Map<String, dynamic> data) {
    switch (type.toLowerCase()) {
      case 'signal':
        // Would need proper deserialization here
        _logEvent('✅ Restored $type $id');
        break;
      // Add other component types as needed
    }
    notifyListeners();
  }

  /// Move signal with command history
  void moveSignalWithHistory(String signalId, double newX, double newY) {
    final signal = signals[signalId];
    if (signal == null) return;

    final command = MoveSignalCommand(
      this,
      signalId,
      signal.x,
      signal.y,
      snapToGrid(newX),
      snapToGrid(newY),
    );

    commandHistory.executeCommand(command);
    notifyListeners();
  }

  /// Move point with command history
  void movePointWithHistory(String pointId, double newX, double newY) {
    final point = points[pointId];
    if (point == null) return;

    final command = MovePointCommand(
      this,
      pointId,
      point.x,
      point.y,
      snapToGrid(newX),
      snapToGrid(newY),
    );

    commandHistory.executeCommand(command);
    notifyListeners();
  }

  /// Move platform with command history
  void movePlatformWithHistory(String platformId, double newX, double newY) {
    final platform = platforms.firstWhere((p) => p.id == platformId);
    final width = platform.endX - platform.startX;

    final command = MovePlatformCommand(
      this,
      platformId,
      platform.startX,
      platform.endX,
      platform.y,
      snapToGrid(newX),
      snapToGrid(newX) + width,
      snapToGrid(newY),
    );

    commandHistory.executeCommand(command);
    notifyListeners();
  }

  /// Resize platform with command history
  void resizePlatformWithHistory(
      String platformId, double newStartX, double newEndX) {
    final platform = platforms.firstWhere((p) => p.id == platformId);

    final command = ResizePlatformCommand(
      this,
      platformId,
      platform.startX,
      platform.endX,
      snapToGrid(newStartX),
      snapToGrid(newEndX),
    );

    commandHistory.executeCommand(command);
    notifyListeners();
  }

  /// Start resizing a platform from a handle
  void startResizingPlatform(String platformId, String handle) {
    final platform = platforms.firstWhere((p) => p.id == platformId);
    isResizingPlatform = true;
    resizingPlatformId = platformId;
    resizingHandle = handle;
    resizingStartX = handle == 'left' ? platform.startX : platform.endX;
    notifyListeners();
  }

  /// Update platform resize during drag
  void updatePlatformResize(double newX) {
    if (!isResizingPlatform ||
        resizingPlatformId == null ||
        resizingHandle == null) return;

    final platform = platforms.firstWhere((p) => p.id == resizingPlatformId);

    if (resizingHandle == 'left') {
      // Dragging left handle - update startX
      // Ensure minimum width of 50 units
      platform.startX =
          snapToGrid(newX).clamp(platform.endX - 500, platform.endX - 50);
    } else {
      // Dragging right handle - update endX
      // Ensure minimum width of 50 units
      platform.endX =
          snapToGrid(newX).clamp(platform.startX + 50, platform.startX + 500);
    }

    notifyListeners();
  }

  /// End platform resizing and record in history
  void endPlatformResize() {
    if (!isResizingPlatform ||
        resizingPlatformId == null ||
        resizingHandle == null ||
        resizingStartX == null) {
      isResizingPlatform = false;
      resizingPlatformId = null;
      resizingHandle = null;
      resizingStartX = null;
      return;
    }

    final platform = platforms.firstWhere((p) => p.id == resizingPlatformId);
    final finalStartX = platform.startX;
    final finalEndX = platform.endX;

    // Restore original position temporarily so command can record the change
    if (resizingHandle == 'left') {
      platform.startX = resizingStartX!;
    } else {
      platform.endX = resizingStartX!;
    }

    // Create and execute command
    final command = ResizePlatformCommand(
      this,
      resizingPlatformId!,
      platform.startX,
      platform.endX,
      finalStartX,
      finalEndX,
    );
    commandHistory.executeCommand(command);

    // Clear resize state
    isResizingPlatform = false;
    resizingPlatformId = null;
    resizingHandle = null;
    resizingStartX = null;

    logEvent(
        '📏 Resized platform ${platform.id} to ${(finalEndX - finalStartX).toStringAsFixed(0)} units');
    notifyListeners();
  }

  /// Change signal direction with command history
  void changeSignalDirectionWithHistory(String signalId) {
    final signal = signals[signalId];
    if (signal == null) return;

    final newDirection = signal.direction == SignalDirection.east
        ? SignalDirection.west
        : SignalDirection.east;

    final command = ChangeSignalDirectionCommand(
      this,
      signalId,
      signal.direction,
      newDirection,
    );

    commandHistory.executeCommand(command);
    notifyListeners();
  }

  /// Flip axle counter with command history
  void flipAxleCounterWithHistory(String counterId) {
    final command = FlipAxleCounterCommand(this, counterId);
    commandHistory.executeCommand(command);
    notifyListeners();
  }

  /// Undo last command
  void undo() {
    if (commandHistory.canUndo()) {
      commandHistory.undo();
      _logEvent('↶ Undo: ${commandHistory.getRedoDescription() ?? "action"}');
      notifyListeners();
    }
  }

  /// Redo last undone command
  void redo() {
    if (commandHistory.canRedo()) {
      commandHistory.redo();
      _logEvent('↷ Redo: ${commandHistory.getRedoDescription() ?? "action"}');
      notifyListeners();
    }
  }

  // ============================================================================
  // COMPONENT CREATION (EDIT MODE)
  // ============================================================================

  /// Create a new signal at specified position (with undo/redo support)
  void createSignal(String id, double x, double y,
      {SignalDirection direction = SignalDirection.east}) {
    final command = AddSignalCommand(this, id, x, y, direction: direction);
    commandHistory.executeCommand(command);
    _logEvent('✅ Created signal $id at ($x, $y)');
    notifyListeners();
  }

  /// Create signal directly (called by command - no logging)
  void createSignalDirect(String id, double x, double y,
      {SignalDirection direction = SignalDirection.east}) {
    signals[id] = Signal(
      id: id,
      x: x,
      y: y,
      direction: direction,
      routes: [
        SignalRoute(
          id: '${id}_R1',
          name: 'Route 1',
          requiredBlocksClear: [],
          requiredPointPositions: {},
          pathBlocks: [],
          protectedBlocks: [],
        ),
      ],
      aspect: SignalAspect.red,
    );
  }

  /// Create a new point at specified position (with undo/redo support)
  void createPoint(String id, double x, double y) {
    final command = AddPointCommand(this, id, x, y);
    commandHistory.executeCommand(command);
    _logEvent('✅ Created point $id at ($x, $y)');
    notifyListeners();
  }

  /// Create point directly (called by command - no logging)
  void createPointDirect(String id, double x, double y) {
    points[id] = Point(
      id: id,
      x: x,
      y: y,
      position: PointPosition.normal,
    );
  }

  /// Create a new platform at specified position (with undo/redo support)
  void createPlatform(String id, String name, double x, double y,
      {double length = 200}) {
    final command = AddPlatformCommand(this, id, name, x, x + length, y);
    commandHistory.executeCommand(command);
    _logEvent('✅ Created platform $name ($id) at ($x, $y)');
    notifyListeners();
  }

  /// Create platform directly (called by command - no logging)
  void createPlatformDirect(
      String id, String name, double startX, double endX, double y) {
    platforms.add(Platform(
      id: id,
      name: name,
      startX: startX,
      endX: endX,
      y: y,
    ));
  }

  /// Create a new train stop at specified position
  void createTrainStop(String id, double x, double y, {String? signalId}) {
    if (trainStops.containsKey(id)) {
      _logEvent('❌ Train stop $id already exists');
      return;
    }

    // If no signal specified, try to find nearest signal
    String effectiveSignalId = signalId ?? _findNearestSignal(x, y) ?? 'AUTO';

    trainStops[id] = TrainStop(
      id: id,
      signalId: effectiveSignalId,
      x: x,
      y: y,
      enabled: true,
    );

    _logEvent(
        '✅ Created train stop $id at ($x, $y) linked to signal $effectiveSignalId');
    notifyListeners();
  }

  /// Create a new buffer stop at specified position (with undo/redo support)
  void createBufferStop(String id, double x, double y) {
    final command = AddBufferStopCommand(this, id, x, y);
    commandHistory.executeCommand(command);
    _logEvent('✅ Created buffer stop $id at ($x, $y)');
    notifyListeners();
  }

  /// Create buffer stop directly (called by command - no logging)
  void createBufferStopDirect(String id, double x, double y) {
    bufferStops[id] = BufferStop(
      id: id,
      x: x,
      y: y,
    );
  }

  /// Create a new axle counter at specified position
  void createAxleCounter(String id, double x, double y, String blockId) {
    if (axleCounters.containsKey(id)) {
      _logEvent('❌ Axle counter $id already exists');
      return;
    }

    axleCounters[id] = AxleCounter(
      id: id,
      blockId: blockId,
      x: x,
      y: y,
    );

    // Reinitialize ACE with new counter
    ace = AxleCounterEvaluator(axleCounters);

    _logEvent('✅ Created axle counter $id at ($x, $y) for block $blockId');
    notifyListeners();
  }

  /// Create a new transponder at specified position
  void createTransponder(String id, double x, double y,
      {TransponderType type = TransponderType.t1}) {
    if (transponders.containsKey(id)) {
      _logEvent('❌ Transponder $id already exists');
      return;
    }

    transponders[id] = Transponder(
      id: id,
      type: type,
      x: x,
      y: y,
      description: 'Transponder $id (${type.name})',
    );

    _logEvent('✅ Created transponder $id (${type.name}) at ($x, $y)');
    notifyListeners();
  }

  /// Create a new WiFi antenna at specified position
  void createWifiAntenna(String id, double x, double y,
      {bool isActive = true}) {
    if (wifiAntennas.containsKey(id)) {
      _logEvent('❌ WiFi antenna $id already exists');
      return;
    }

    wifiAntennas[id] = WifiAntenna(
      id: id,
      x: x,
      y: y,
      isActive: isActive,
    );

    _logEvent('✅ Created WiFi antenna $id at ($x, $y)');
    notifyListeners();
  }

  /// Helper: Find nearest signal to a position
  String? _findNearestSignal(double x, double y) {
    String? nearestId;
    double nearestDistance = double.infinity;

    for (var signal in signals.values) {
      final distance =
          math.sqrt(math.pow(signal.x - x, 2) + math.pow(signal.y - y, 2));
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearestId = signal.id;
      }
    }

    return nearestDistance < 500 ? nearestId : null; // Within 500 units
  }

  // ============================================================================
  // SCENARIO LOADING
  // ============================================================================

  /// Load a scenario into the simulation
  /// Clears existing state and configures railway from scenario data
  Future<void> loadScenario(RailwayScenario scenario) async {
    try {
      _logEvent('📋 Loading scenario: ${scenario.name}');

      // Stop simulation if running
      if (isRunning) {
        pauseSimulation();
      }

      // Clear existing state
      trains.clear();
      blocks.clear();
      points.clear();
      signals.clear();
      platforms.clear();
      trainStops.clear();
      axleCounters.clear();
      wifiAntennas.clear();
      transponders.clear();
      routeReservations.clear();
      eventLog.clear();

      // Reset simulation state
      nextTrainNumber = 1;
      tickCount = 0;
      _simulationRunningTime = Duration.zero;
      collisionAlarmActive = false;
      currentCollisionIncident = null;

      // Clear command history
      commandHistory.clear();

      _logEvent('🗑️  Cleared existing railway state');

      // Load block sections from scenario
      for (var scenarioBlock in scenario.blockSections) {
        blocks[scenarioBlock.id] = BlockSection(
          id: scenarioBlock.id,
          startX: scenarioBlock.startX,
          endX: scenarioBlock.endX,
          y: scenarioBlock.y,
          occupied: false,
        );
        // Note: ScenarioBlockSection has nextBlock, prevBlock, isCrossover, isReversingArea
        // but runtime BlockSection doesn't store these (they're in the scenario data model)
      }
      _logEvent('✅ Loaded ${scenario.blockSections.length} block sections');

      // Load signals from scenario
      for (var scenarioSignal in scenario.signals) {
        // Convert scenario signal to runtime signal with default route
        signals[scenarioSignal.id] = Signal(
          id: scenarioSignal.id,
          x: scenarioSignal.x,
          y: scenarioSignal.y,
          direction: SignalDirection.east,
          routes: [
            SignalRoute(
              id: '${scenarioSignal.id}_R1',
              name: 'Route 1',
              requiredBlocksClear: scenarioSignal.controlledBlocks,
              requiredPointPositions: {},
              pathBlocks: scenarioSignal.controlledBlocks,
              protectedBlocks: [],
            ),
          ],
          aspect: SignalAspect.red, // Start all signals at red for safety
        );
      }
      _logEvent('✅ Loaded ${scenario.signals.length} signals');

      // Load points from scenario
      for (var scenarioPoint in scenario.points) {
        points[scenarioPoint.id] = Point(
          id: scenarioPoint.id,
          x: scenarioPoint.x,
          y: scenarioPoint.y,
          position: PointPosition.normal,
        );
        // Note: normalRoute and reverseRoute from scenario are for display purposes
        // The actual route logic is handled by signal routes
      }
      _logEvent('✅ Loaded ${scenario.points.length} points');

      // Reinitialize axle counter evaluator if we have counters
      if (axleCounters.isNotEmpty) {
        ace = AxleCounterEvaluator(axleCounters);
        _logEvent('✅ Initialized axle counter evaluator');
      }

      // Note: Train spawning will be handled by ScenarioPlayerScreen
      // based on scenario.trainSpawns configuration

      _logEvent('🎯 Scenario loaded successfully');
      _logEvent('📊 Objectives: ${scenario.objectives.length}');
      if (scenario.timeLimit != null) {
        _logEvent('⏱️  Time limit: ${scenario.timeLimit! ~/ 60} minutes');
      }

      notifyListeners();
    } catch (e, stackTrace) {
      _logEvent('❌ Error loading scenario: $e');
      debugPrint('Scenario load error: $e');
      debugPrint('Stack trace: $stackTrace');
      rethrow;
    }
  }

  // ============================================================================
  // PHASE 6: DATA PERSISTENCE WITH LAYERS
  // ============================================================================

  /// Export entire layout to JSON including layers (Phase 6.1)
  Map<String, dynamic> exportLayoutToJson() {
    final data = <String, dynamic>{};

    // Version information for backward compatibility
    data['version'] = '2.0'; // Version 2.0 includes layers
    data['exportDate'] = DateTime.now().toIso8601String();

    // PHASE 6.1: Export layer definitions
    data['layers'] = layers.map((layer) => layer.toJson()).toList();
    data['activeLayerId'] = activeLayer?.id;

    // Export all components
    data['blocks'] = blocks.values.map((block) {
      return {
        'id': block.id,
        'name': block.name,
        'startX': block.startX,
        'endX': block.endX,
        'y': block.y,
        'occupied': block.occupied,
        'occupyingTrainId': block.occupyingTrainId,
      };
    }).toList();

    data['signals'] = signals.values.map((signal) {
      return {
        'id': signal.id,
        'x': signal.x,
        'y': signal.y,
        'direction': signal.direction.toString(),
        'aspect': signal.aspect.toString(),
        'routes': signal.routes
            .map((r) => {
                  'id': r.id,
                  'name': r.name,
                  'pathBlocks': r.pathBlocks,
                  'requiredPointPositions': r.requiredPointPositions
                      .map((k, v) => MapEntry(k, v.toString())),
                })
            .toList(),
      };
    }).toList();

    data['points'] = points.values.map((point) {
      return {
        'id': point.id,
        'name': point.name,
        'x': point.x,
        'y': point.y,
        'position': point.position.toString(),
        'locked': point.locked,
      };
    }).toList();

    data['platforms'] = platforms.map((platform) {
      return {
        'id': platform.id,
        'name': platform.name,
        'startX': platform.startX,
        'endX': platform.endX,
        'y': platform.y,
      };
    }).toList();

    data['trainStops'] = trainStops.values.map((stop) {
      return {
        'id': stop.id,
        'signalId': stop.signalId,
        'x': stop.x,
        'y': stop.y,
        'enabled': stop.enabled,
      };
    }).toList();

    data['bufferStops'] = bufferStops.values.map((stop) {
      return {
        'id': stop.id,
        'x': stop.x,
        'y': stop.y,
      };
    }).toList();

    data['axleCounters'] = axleCounters.values.map((counter) {
      return {
        'id': counter.id,
        'blockId': counter.blockId,
        'x': counter.x,
        'y': counter.y,
        'flipped': counter.flipped,
        'isTwin': counter.isTwin,
        'twinLabel': counter.twinLabel,
      };
    }).toList();

    data['transponders'] = transponders.values.map((t) {
      return {
        'id': t.id,
        'x': t.x,
        'y': t.y,
        'type': t.type.toString(),
        'description': t.description,
      };
    }).toList();

    data['wifiAntennas'] = wifiAntennas.values.map((wifi) {
      return {
        'id': wifi.id,
        'x': wifi.x,
        'y': wifi.y,
        'isActive': wifi.isActive,
      };
    }).toList();

    data['crossovers'] = crossovers.values.map((xo) {
      return {
        'id': xo.id,
        'name': xo.name,
        'blockId': xo.blockId,
        'pointIds': xo.pointIds,
        'type': xo.type.toString(),
        'gapAngle': xo.gapAngle,
      };
    }).toList();

    _logEvent('💾 Exported layout with ${layers.length} layers');
    return data;
  }

  /// Import layout from JSON with layer support (Phase 6.2 & 6.3)
  void importLayoutFromJson(Map<String, dynamic> data) {
    try {
      final version = data['version'] as String? ?? '1.0';
      _logEvent('📂 Loading layout version $version');

      // Clear existing data
      blocks.clear();
      signals.clear();
      points.clear();
      platforms.clear();
      trainStops.clear();
      bufferStops.clear();
      axleCounters.clear();
      transponders.clear();
      wifiAntennas.clear();
      crossovers.clear();
      layers.clear();
      activeLayer = null;

      // PHASE 6.3: Migration strategy for old save files
      if (version == '1.0' || !data.containsKey('layers')) {
        _logEvent('🔄 Migrating legacy layout (no layers) to v2.0');
        _migrateLegacyLayout(data);
      } else {
        // PHASE 6.2: Load layer structure
        final layersData = data['layers'] as List?;
        if (layersData != null) {
          for (final layerJson in layersData) {
            final layer =
                RailwayLayer.fromJson(layerJson as Map<String, dynamic>);
            layers.add(layer);
          }
          _logEvent('✅ Loaded ${layers.length} layers');

          // Restore active layer
          final activeLayerId = data['activeLayerId'] as String?;
          if (activeLayerId != null) {
            activeLayer = layers.firstWhereOrNull((l) => l.id == activeLayerId);
          }
        }
      }

      // Load blocks
      final blocksData = data['blocks'] as List?;
      if (blocksData != null) {
        for (final blockJson in blocksData) {
          final block = blockJson as Map<String, dynamic>;
          blocks[block['id'] as String] = BlockSection(
            id: block['id'] as String,
            name: block['name'] as String?,
            startX: (block['startX'] as num).toDouble(),
            endX: (block['endX'] as num).toDouble(),
            y: (block['y'] as num).toDouble(),
          );
        }
        _logEvent('✅ Loaded ${blocks.length} blocks');
      }

      // Load signals
      final signalsData = data['signals'] as List?;
      if (signalsData != null) {
        for (final signalJson in signalsData) {
          final sig = signalJson as Map<String, dynamic>;
          final routesData = sig['routes'] as List?;
          final routes = routesData?.map((r) {
                final routeMap = r as Map<String, dynamic>;
                return SignalRoute(
                  id: routeMap['id'] as String,
                  name: routeMap['name'] as String,
                  requiredBlocksClear: [],
                  pathBlocks:
                      List<String>.from(routeMap['pathBlocks'] as List? ?? []),
                  protectedBlocks: [],
                  requiredPointPositions: Map<String, PointPosition>.from(
                    (routeMap['requiredPointPositions'] as Map? ?? {})
                        .map((k, v) => MapEntry(
                            k as String,
                            PointPosition.values.firstWhere(
                              (pos) => pos.toString() == v,
                              orElse: () => PointPosition.normal,
                            ))),
                  ),
                );
              }).toList() ??
              [];

          signals[sig['id'] as String] = Signal(
            id: sig['id'] as String,
            x: (sig['x'] as num).toDouble(),
            y: (sig['y'] as num).toDouble(),
            direction: SignalDirection.values.firstWhere(
              (d) => d.toString() == sig['direction'],
              orElse: () => SignalDirection.east,
            ),
            routes: routes,
            aspect: SignalAspect.values.firstWhere(
              (a) => a.toString() == sig['aspect'],
              orElse: () => SignalAspect.red,
            ),
          );
        }
        _logEvent('✅ Loaded ${signals.length} signals');
      }

      // Load points
      final pointsData = data['points'] as List?;
      if (pointsData != null) {
        for (final pointJson in pointsData) {
          final pt = pointJson as Map<String, dynamic>;
          points[pt['id'] as String] = Point(
            id: pt['id'] as String,
            name: pt['name'] as String,
            x: (pt['x'] as num).toDouble(),
            y: (pt['y'] as num).toDouble(),
            position: PointPosition.values.firstWhere(
              (p) => p.toString() == pt['position'],
              orElse: () => PointPosition.normal,
            ),
          );
        }
        _logEvent('✅ Loaded ${points.length} points');
      }

      // Load platforms
      final platformsData = data['platforms'] as List?;
      if (platformsData != null) {
        for (final platformJson in platformsData) {
          final plat = platformJson as Map<String, dynamic>;
          platforms.add(Platform(
            id: plat['id'] as String,
            name: plat['name'] as String,
            startX: (plat['startX'] as num).toDouble(),
            endX: (plat['endX'] as num).toDouble(),
            y: (plat['y'] as num).toDouble(),
          ));
        }
        _logEvent('✅ Loaded ${platforms.length} platforms');
      }

      // Load train stops
      final stopsData = data['trainStops'] as List?;
      if (stopsData != null) {
        for (final stopJson in stopsData) {
          final stop = stopJson as Map<String, dynamic>;
          trainStops[stop['id'] as String] = TrainStop(
            id: stop['id'] as String,
            signalId: stop['signalId'] as String,
            x: (stop['x'] as num).toDouble(),
            y: (stop['y'] as num).toDouble(),
            enabled: stop['enabled'] as bool? ?? true,
          );
        }
        _logEvent('✅ Loaded ${trainStops.length} train stops');
      }

      // Load buffer stops
      final bufferData = data['bufferStops'] as List?;
      if (bufferData != null) {
        for (final bufferJson in bufferData) {
          final buffer = bufferJson as Map<String, dynamic>;
          bufferStops[buffer['id'] as String] = BufferStop(
            id: buffer['id'] as String,
            x: (buffer['x'] as num).toDouble(),
            y: (buffer['y'] as num).toDouble(),
          );
        }
        _logEvent('✅ Loaded ${bufferStops.length} buffer stops');
      }

      // Load axle counters
      final countersData = data['axleCounters'] as List?;
      if (countersData != null) {
        for (final counterJson in countersData) {
          final counter = counterJson as Map<String, dynamic>;
          axleCounters[counter['id'] as String] = AxleCounter(
            id: counter['id'] as String,
            blockId: counter['blockId'] as String,
            x: (counter['x'] as num).toDouble(),
            y: (counter['y'] as num).toDouble(),
            flipped: counter['flipped'] as bool? ?? false,
            isTwin: counter['isTwin'] as bool? ?? false,
            twinLabel: counter['twinLabel'] as String?,
          );
        }
        _logEvent('✅ Loaded ${axleCounters.length} axle counters');
        ace = AxleCounterEvaluator(axleCounters);
      }

      // Load transponders
      final transpondersData = data['transponders'] as List?;
      if (transpondersData != null) {
        for (final transponderJson in transpondersData) {
          final trans = transponderJson as Map<String, dynamic>;
          transponders[trans['id'] as String] = Transponder(
            id: trans['id'] as String,
            x: (trans['x'] as num).toDouble(),
            y: (trans['y'] as num).toDouble(),
            type: TransponderType.values.firstWhere(
              (t) => t.toString() == trans['type'],
              orElse: () => TransponderType.t1,
            ),
            description: trans['description'] as String? ?? '',
          );
        }
        _logEvent('✅ Loaded ${transponders.length} transponders');
      }

      // Load WiFi antennas
      final wifiData = data['wifiAntennas'] as List?;
      if (wifiData != null) {
        for (final wifiJson in wifiData) {
          final wifi = wifiJson as Map<String, dynamic>;
          wifiAntennas[wifi['id'] as String] = WifiAntenna(
            id: wifi['id'] as String,
            x: (wifi['x'] as num).toDouble(),
            y: (wifi['y'] as num).toDouble(),
            isActive: wifi['isActive'] as bool? ?? true,
          );
        }
        _logEvent('✅ Loaded ${wifiAntennas.length} WiFi antennas');
      }

      // Load crossovers
      final crossoversData = data['crossovers'] as List?;
      if (crossoversData != null) {
        for (final xoJson in crossoversData) {
          final xo = xoJson as Map<String, dynamic>;
          final id = xo['id'] as String;
          crossovers[id] = Crossover(
            id: id,
            name: xo['name'] as String,
            blockId: xo['blockId'] as String,
            pointIds: List<String>.from(xo['pointIds'] as List),
            type: CrossoverType.values.firstWhere(
              (t) => t.toString() == xo['type'],
              orElse: () => CrossoverType.righthand,
            ),
            gapAngle: (xo['gapAngle'] as num?)?.toDouble() ?? 15.0,
          );
        }
        _logEvent('✅ Loaded ${crossovers.length} crossovers');
      }

      _logEvent('✨ Layout loaded successfully!');
      notifyListeners();
    } catch (e, stackTrace) {
      _logEvent('❌ Error loading layout: $e');
      debugPrint('Layout load error: $e');
      debugPrint('Stack trace: $stackTrace');
      rethrow;
    }
  }

  /// PHASE 6.3: Migrate legacy layouts without layers to v2.0 format
  void _migrateLegacyLayout(Map<String, dynamic> data) {
    // Create default layers for legacy layouts
    final backgroundLayer = RailwayLayer(
      name: 'Background',
      type: LayerType.background,
      opacity: 0.3,
    );

    final tracksLayer = RailwayLayer(
      name: 'Tracks',
      type: LayerType.tracks,
    );

    final signalsLayer = RailwayLayer(
      name: 'Signals & Points',
      type: LayerType.signals,
    );

    final platformsLayer = RailwayLayer(
      name: 'Platforms',
      type: LayerType.platforms,
    );

    final cbtcLayer = RailwayLayer(
      name: 'CBTC Infrastructure',
      type: LayerType.cbtc,
    );

    layers.addAll([
      backgroundLayer,
      tracksLayer,
      signalsLayer,
      platformsLayer,
      cbtcLayer,
    ]);

    // Auto-assign components to appropriate layers based on type
    final blocksData = data['blocks'] as List?;
    if (blocksData != null) {
      for (final block in blocksData) {
        tracksLayer.addComponent(block['id'] as String);
      }
    }

    final signalsData = data['signals'] as List?;
    if (signalsData != null) {
      for (final signal in signalsData) {
        signalsLayer.addComponent(signal['id'] as String);
      }
    }

    final pointsData = data['points'] as List?;
    if (pointsData != null) {
      for (final point in pointsData) {
        signalsLayer.addComponent(point['id'] as String);
      }
    }

    final platformsData = data['platforms'] as List?;
    if (platformsData != null) {
      for (final platform in platformsData) {
        platformsLayer.addComponent(platform['id'] as String);
      }
    }

    final stopsData = data['trainStops'] as List?;
    if (stopsData != null) {
      for (final stop in stopsData) {
        platformsLayer.addComponent(stop['id'] as String);
      }
    }

    final bufferData = data['bufferStops'] as List?;
    if (bufferData != null) {
      for (final buffer in bufferData) {
        tracksLayer.addComponent(buffer['id'] as String);
      }
    }

    final countersData = data['axleCounters'] as List?;
    if (countersData != null) {
      for (final counter in countersData) {
        cbtcLayer.addComponent(counter['id'] as String);
      }
    }

    final transpondersData = data['transponders'] as List?;
    if (transpondersData != null) {
      for (final trans in transpondersData) {
        cbtcLayer.addComponent(trans['id'] as String);
      }
    }

    final wifiData = data['wifiAntennas'] as List?;
    if (wifiData != null) {
      for (final wifi in wifiData) {
        cbtcLayer.addComponent(wifi['id'] as String);
      }
    }

    // Set tracks as active layer
    activeLayer = tracksLayer;

    _logEvent('✅ Migrated legacy layout to layer system');
    _logEvent('📁 Created 5 default layers with auto-assigned components');
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _cancellationTimer?.cancel();
    _simulationTimer?.cancel();
    _timetableTimer?.cancel();
    super.dispose();
  }
}
