import 'package:flutter/widgets.dart';

import '../core/ph.dart';
import 'logic.dart';

IconData areaIcon(Move m) => m.timed ? Ph.personSimpleTaiChi : (m.area == 'Core' ? Ph.barbell : Ph.personSimple);
