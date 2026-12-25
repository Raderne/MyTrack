import 'package:flutter/widgets.dart';

import '../core/ph.dart';

/// The icons a habit can have, by the key stored with it.
final icons = <String, IconData>{
  'ph-cigarette': Ph.cigarette,
  'ph-device-mobile': Ph.deviceMobile,
  'ph-cookie': Ph.cookie,
  'ph-moon': Ph.moon,
  'ph-wine': Ph.wine,
  'ph-game-controller': Ph.gameController,
  'ph-coffee': Ph.coffee,
  'ph-hamburger': Ph.hamburger,
  'ph-shopping-cart': Ph.shoppingCart,
  'ph-television': Ph.television,
  'ph-hand': Ph.hand,
  'ph-lightning': Ph.lightning,
};
IconData iconOf(String key) => icons[key] ?? Ph.hand;
