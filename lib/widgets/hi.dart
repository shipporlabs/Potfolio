import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../theme.dart';

/// Every Hugeicons glyph the app uses, in one place. If the package renames an
/// icon, this is the only file to touch.
class Hi {
  static final home = HugeIcons.strokeRoundedHome01;
  static final search = HugeIcons.strokeRoundedSearch01;
  static final bell = HugeIcons.strokeRoundedNotification01;
  static final wallet = HugeIcons.strokeRoundedWallet01;
  static final add = HugeIcons.strokeRoundedAdd01;
  static final gift = HugeIcons.strokeRoundedGift;
  static final chart = HugeIcons.strokeRoundedChartLineData01;
  static final candles = HugeIcons.strokeRoundedChartCandlestick;
  static final coins = HugeIcons.strokeRoundedCoins01;
  static final bitcoin = HugeIcons.strokeRoundedBitcoin01;
  static final football = HugeIcons.strokeRoundedFootball;
  static final trophy = HugeIcons.strokeRoundedTrophy;
  static final receipt = HugeIcons.strokeRoundedReceipt;
  static final qr = HugeIcons.strokeRoundedQrCode;
  static final copy = HugeIcons.strokeRoundedCopy01;
  static final share = HugeIcons.strokeRoundedShare08;
  static final link = HugeIcons.strokeRoundedLink01;
  static final close = HugeIcons.strokeRoundedCancel01;
  static final back = HugeIcons.strokeRoundedArrowLeft01;
  static final tick = HugeIcons.strokeRoundedTick02;
  static final tickCircle = HugeIcons.strokeRoundedCheckmarkCircle02;
  static final users = HugeIcons.strokeRoundedUserGroup;
  static final robot = HugeIcons.strokeRoundedRobot01;
  static final sparkles = HugeIcons.strokeRoundedSparkles;
  static final eye = HugeIcons.strokeRoundedView;
  static final eyeOff = HugeIcons.strokeRoundedViewOff;
  static final up = HugeIcons.strokeRoundedArrowUpRight01;
  static final down = HugeIcons.strokeRoundedArrowDownLeft01;
  static final chevron = HugeIcons.strokeRoundedArrowDown01;
  static final bank = HugeIcons.strokeRoundedBank;
  static final compass = HugeIcons.strokeRoundedCompass01;
  static final pie = HugeIcons.strokeRoundedPieChart01;
  static final activity = HugeIcons.strokeRoundedActivity01;
  static final swap = HugeIcons.strokeRoundedArrowUpDown;
  static final shield = HugeIcons.strokeRoundedShield01;
  static final note = HugeIcons.strokeRoundedNote01;
  static final send = HugeIcons.strokeRoundedSent;
  static final flash = HugeIcons.strokeRoundedFlash;
}

/// A Hugeicons glyph that takes the surrounding icon colour unless one is given.
class HIcon extends StatelessWidget {
  final dynamic icon;
  final double size;
  final Color? color;
  const HIcon(this.icon, {super.key, this.size = 22, this.color});

  @override
  Widget build(BuildContext context) =>
      HugeIcon(icon: icon, color: color ?? IconTheme.of(context).color ?? PColors.navy, size: size);
}
