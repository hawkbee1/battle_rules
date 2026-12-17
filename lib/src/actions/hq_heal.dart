import 'package:battle_rules/src/actions/action_result.dart';
import 'package:battle_rules/src/actions/role_actions.dart';
import 'package:battle_rules/src/ap/ap_pool.dart';
import 'package:battle_rules/src/combat/damage.dart';
import 'package:battle_rules/src/data/battle_settings.dart';

/// The HQ heals [target], whose health is [health], ordered at battle time
/// [now]: at once, `hq.heal_ap` from its own AP [pool] restores `hq.heal` HP
/// (HQ-50, decision 262). Friendly units only, never the HQ (decision 139);
/// refused when the HQ has fewer AP now (COMBAT-06, decision 245).
ActionResult healFromHq({
  required HqSettings hq,
  required ActionTarget target,
  required Health health,
  required ApPool pool,
  required Duration now,
}) {
  if (!target.friendly) {
    return const ActionRefused(ActionRefusal.targetNotFriendly);
  }
  if (target.isHq) return const ActionRefused(ActionRefusal.targetIsHq);
  final paid = pool.pay(hq.healAp, now);
  if (paid == null) return const ActionRefused(ActionRefusal.notEnoughAp);
  return Healed(at: now, pool: paid, health: health.healed(hq.heal));
}
