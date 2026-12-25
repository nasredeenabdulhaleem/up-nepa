/// Upgrades: what is offered after UP NEPA! and what each one does.
library;

import 'sim.dart';

enum Upgrade {
  bigTorch,
  freshBatteries,
  rechargeableLamp,
  mosquitoCoil,
  mamasSlippers,
  inverter,
  runningShoes,
  suya,
}

class UpgradeRules extends RulesModule {
  /// How many times each upgrade has been taken this run.
  final Map<Upgrade, int> levels = {};

  int level(Upgrade u) => levels[u] ?? 0;

  @override
  void reset(GameSim s) => levels.clear();

  /// Up to three different upgrades to offer. Empty means no choice is shown.
  List<Upgrade> rollOffer(GameSim s) => const [];

  /// The player took [u].
  void apply(GameSim s, Upgrade u) {
    levels[u] = level(u) + 1;
  }
}
