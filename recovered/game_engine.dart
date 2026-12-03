// Recovered from package:campus_dynasty/game.dart (Campus Dynasty 0.8.33, Dart 2.4 AOT, arm64).
// Hand-translated from `scripts/cdre.py disasm` output. Function/field/string names are real
// (from the snapshot); names marked <label> are mine because locals are not kept in AOT builds.
//
// Conventions used below:
//   * All numeric constants are already un-tagged (Smi `#0x1f4` pushed as an object = 250).
//   * `x.round()` stands for the compiled `x.roundToDouble().toInt()` sequence.
//   * Every success check is `chance >= random.nextInt(1000)`, i.e. chance is per-mille.
//   * `random` is the top-level `Random random` in files/global_variables.dart.

// ---------------------------------------------------------------------------------------------
// gameEngine(...) closure context (captured variables), from the stores in gameEngine @ 0x2f4a00
// ---------------------------------------------------------------------------------------------
//   ctx[12]  <playerBox>    LinkedHashMap  player.id  -> Map<String, num>  ('fga','fta','ftm','points','minutes',...)
//   ctx[14]  <lineups>      Map            schoolid   -> Map<?, Player>   (players on the floor)
//   ctx[15]  <teamOffense>  Map literal    schoolid   -> Map  with key 'offense'
//   ctx[16]  <score>        Map            schoolid   -> int
//   ctx[18]  <teamBox>      Map literal    school.id  -> Map<String, num>  (same stat keys as playerBox)
//   ctx[19]  <teamDefense>  Map literal    schoolid   -> Map  with keys 'deftpt','defmid','defins',
//                                                       'defstar','defnonstar','stl','bcf'
//   ctx[20]  = 1200         <clock>  (seconds per half, presumably)
//   ctx[21]  = 1            <period>
//   ctx[25]  = 4            <skillGapWeight>
//   ctx[29]  = increaseScore closure
// (slot numbers are Context word offsets; variable index = slot - 3)

// ---------------------------------------------------------------------------------------------
// gameEngine.<closure:increaseScore>  @ 0x363120
// ---------------------------------------------------------------------------------------------
void increaseScore(int points, School school, Player player) {
  playerBox[player.id]['points'] = playerBox[player.id]['points'] + points;
  teamBox[school.id]['points'] = teamBox[school.id]['points'] + points;
  score[school.id] = score[school.id] + points;
}

// ---------------------------------------------------------------------------------------------
// gameEngine.<closure:getFreeThrowResult>  @ 0x359520
// ---------------------------------------------------------------------------------------------
bool getFreeThrowResult(School school, Player player) {
  int chance = (player.sho + player.mid) * 5;            // e.g. sho 70, mid 70 -> 700 -> 70%
  bool made = chance >= random.nextInt(1000);

  playerBox[player.id]['fta'] = playerBox[player.id]['fta'] + 1;
  teamBox[school.id]['fta'] = teamBox[school.id]['fta'] + 1;
  if (made) {
    playerBox[player.id]['ftm'] = playerBox[player.id]['ftm'] + 1;
    teamBox[school.id]['ftm'] = teamBox[school.id]['ftm'] + 1;
    increaseScore(1, school, player);
  }
  return made;
}

// ---------------------------------------------------------------------------------------------
// gameEngine.<closure:getPlayerMatchupResult>  @ 0x35c620 (15.5 KB)
// ---------------------------------------------------------------------------------------------
// `offense` is the ball-side player (shooter / ball handler), `defense` the matched-up defender.
// Returns true when the action succeeds for the side named by `action`.
// The named parameter `weighted` is type-checked but never read (its frame slot is reused).
bool getPlayerMatchupResult(Player offense, Player defense, String action, {bool weighted}) {
  // Is the offensive player the best "sho" rating among his team's players on the floor?
  // (anonymous inner closure @ 0x340b00 is `(Player p) => [p.sho]`)
  bool isTopShooter =
      offense.sho >= lineups[offense.schoolid].values.expand((p) => [p.sho]).reduce(max);

  var tDef = teamDefense[defense.schoolid];
  var tOff = teamOffense[offense.schoolid];
  var offBox = playerBox[offense.id];
  var defBox = playerBox[defense.id];
  String starKey = isTopShooter ? 'defstar' : 'defnonstar';

  int chance;
  switch (action) {
    // ---- shot makes ------------------------------------------------------------------------
    case 'tpt': // three-pointer                                                    @ 0x35c9b4
      chance = 250 + tDef['def' + action] + tDef[starKey]
          + offense.tpt
          + (150 - defense.ped)
          + tOff['offense']
          + 4 * (offense.tpt - (defense.ped * 4 / 5 + defense.blk / 5).round())
          - 2 * offBox['fga']
          - offBox['minutes'].round()
          + (defBox['minutes'] / 2).round();
      break;

    case 'mid': // mid-range                                                        @ 0x35d058
      chance = 300 + tDef['def' + action] + tDef[starKey]
          + offense.mid
          + (150 - average([defense.ped, defense.ind]))
          + tOff['offense']
          + 4 * (offense.mid - (defense.ped * 3 / 5 + defense.ind / 5 + defense.blk / 5).round())
          - 2 * offBox['fga']
          - offBox['minutes'].round()
          + (defBox['minutes'] / 2).round();
      break;

    case 'ins': // inside                                                           @ 0x35d7a4
      chance = 350 + tDef['def' + action] + tDef[starKey]
          + offense.ins
          + (150 - defense.ind)
          + tOff['offense']
          + 4 * (offense.ins - (defense.ind * 4 / 5 + defense.blk / 5).round())
          - 2 * offBox['fga']
          - offBox['minutes'].round()
          + (defBox['minutes'] / 2).round();
      break;

    // ---- defensive events (true = defense wins) ------------------------------------------
    case 'stl': // steal                                                            @ 0x35de44
      chance = 130 + tDef['stl']
          - tOff['offense']
          - 4 * (offense.drb - (defense.stl * 4 / 5 + defense.ped / 5).round())
          + (offBox['minutes'] / 2).round()
          - defBox['minutes'].round();
      break;

    case 'blk': // block                                                            @ 0x35e298
      chance = 80 + tDef['defins']
          - tOff['offense']
          - 4 * (offense.sho - (defense.blk * 4 / 5 + defense.ind / 5).round())
          + (offBox['minutes'] / 2).round()
          - defBox['minutes'].round();
      break;

    case 'bcf': // <unknown meaning; offense-favoured, no fatigue terms>            @ 0x35e6f0
      chance = 130 + tDef['bcf']
          + tOff['offense']
          + 4 * (offense.drb - (defense.ped * 4 / 5 + defense.ind / 5).round());
      break;

    // ---- '*a' / '*f' families: identical formula, only the base differs -----------------
    // No team-defense terms and no x4 weight on the skill gap. Meaning of the a/f suffixes
    // is not confirmed yet (guess: a = attempt, f = foul drawn) - check the callers in `play`.
    case 'tpa': case 'tpf':                                                // @ 0x35e9fc / 0x35f3e8
      chance = (action == 'tpa' ? 20 : 30)
          + (tOff['offense'] / 10).round()
          + (offense.tpt - (defense.ped * 4 / 5 + defense.blk / 5).round())
          - offBox['minutes'].round()
          + defBox['minutes'].round();
      break;

    case 'mra': case 'mrf':                                                // @ 0x35ed24 / 0x35f734
      chance = (action == 'mra' ? 60 : 120)
          + (tOff['offense'] / 10).round()
          + (offense.mid - (defense.ped * 2 / 5 + defense.ind * 2 / 5 + defense.blk / 5).round())
          - offBox['minutes'].round()
          + defBox['minutes'].round();
      break;

    case 'ina': case 'inf':                                                // @ 0x35f09c / 0x35faac
      chance = (action == 'ina' ? 100 : 220)
          + (tOff['offense'] / 10).round()
          + (offense.ins - (defense.ind * 4 / 5 + defense.blk / 5).round())
          - offBox['minutes'].round()
          + defBox['minutes'].round();
      break;
  }
  return chance >= random.nextInt(1000);                               // shared tail @ 0x35fdf8
}
