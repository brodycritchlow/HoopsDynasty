/// model/recruit.dart: a high-school prospect (Save..Recruits). Field names follow Recruit.toJson.
class Recruit {
  Recruit({
    required this.id,
    required this.firstname,
    required this.lastname,
    required this.suffixname,
    required this.highSchool,
    required this.highSchoolId,
    required this.schoolcolor,
    required this.jersey,
    required this.position,
    required this.positionid,
    required this.height,
    required this.weight,
    required this.appearance,
    required this.archetype,
    required this.overall,
    required this.offense,
    required this.defense,
    required this.sho,
    required this.ins,
    required this.mid,
    required this.tpt,
    required this.drb,
    required this.pas,
    required this.reb,
    required this.ped,
    required this.ind,
    required this.stl,
    required this.blk,
    required this.pot,
    required this.ppg,
    required this.apg,
    required this.rpg,
    required this.spg,
    required this.bpg,
    required this.personalitytype,
    required this.traits,
    this.committed = -1,
  });

  final int id;
  final String firstname, lastname, suffixname;
  String get name => '$firstname $lastname${suffixname.isNotEmpty ? ' $suffixname' : ''}';

  /// High school ('school' / 'schoolid' in the original: an index into highSchoolList).
  final String highSchool;
  final int highSchoolId;
  final String schoolcolor;
  String jersey;
  final String position;
  final int positionid;
  final String height, weight, appearance;
  final int archetype, overall, offense, defense;
  final int sho, ins, mid, tpt, drb, pas, reb, ped, ind, stl, blk, pot;
  final double ppg, apg, rpg, spg, bpg;
  final int personalitytype;

  /// loyalty, iq, discipline, ethic, hype, morale, clutch, leadership, confidence, stamina, durability.
  final Map<String, int> traits;

  /// The college the recruit committed to; -1 while uncommitted.
  int committed;
  int natrank = 0, posrank = 0, stateRank = 0;

  bool get isCommitted => committed >= 0;

  /// A transfer from the portal (not in the original): the player (league.portalPlayers) and the school
  /// he left; -1 for a high-school recruit. [highSchool] then holds that school's name.
  int transferPlayer = -1, transferFrom = -1;
  bool get isTransfer => transferPlayer >= 0;

  /// A transfer's stars on the portal's own scale (RecruitFactory.rateTransfers); 0 until rated.
  int transferStars = 0;

  Map<String, dynamic> toJson() => {
    'id': id,
    'firstname': firstname,
    'lastname': lastname,
    'suffixname': suffixname,
    'school': highSchool,
    'schoolid': highSchoolId,
    'schoolcolor': schoolcolor,
    'jersey': jersey,
    'position': position,
    'positionid': positionid,
    'height': height,
    'weight': weight,
    'appearance': appearance,
    'archetype': archetype,
    'overall': overall,
    'offense': offense,
    'defense': defense,
    'sho': sho,
    'ins': ins,
    'mid': mid,
    'tpt': tpt,
    'drb': drb,
    'pas': pas,
    'reb': reb,
    'ped': ped,
    'ind': ind,
    'stl': stl,
    'blk': blk,
    'pot': pot,
    'ppg': ppg,
    'apg': apg,
    'rpg': rpg,
    'spg': spg,
    'bpg': bpg,
    'personalitytype': personalitytype,
    'traits': traits,
    'committed': committed,
    'natrank': natrank,
    'posrank': posrank,
    'stateRank': stateRank,
    if (isTransfer) 'transferPlayer': transferPlayer,
    if (isTransfer) 'transferFrom': transferFrom,
    if (transferStars > 0) 'transferStars': transferStars,
  };

  factory Recruit.fromJson(Map<String, dynamic> j) =>
      Recruit(
          id: j['id'] as int,
          firstname: j['firstname'] as String,
          lastname: j['lastname'] as String,
          suffixname: j['suffixname'] as String,
          highSchool: j['school'] as String,
          highSchoolId: j['schoolid'] as int,
          schoolcolor: j['schoolcolor'] as String,
          jersey: j['jersey'] as String,
          position: j['position'] as String,
          positionid: j['positionid'] as int,
          height: j['height'] as String,
          weight: j['weight'] as String,
          appearance: j['appearance'] as String,
          archetype: j['archetype'] as int,
          overall: j['overall'] as int,
          offense: j['offense'] as int,
          defense: j['defense'] as int,
          sho: j['sho'] as int,
          ins: j['ins'] as int,
          mid: j['mid'] as int,
          tpt: j['tpt'] as int,
          drb: j['drb'] as int,
          pas: j['pas'] as int,
          reb: j['reb'] as int,
          ped: j['ped'] as int,
          ind: j['ind'] as int,
          stl: j['stl'] as int,
          blk: j['blk'] as int,
          pot: j['pot'] as int,
          ppg: (j['ppg'] as num).toDouble(),
          apg: (j['apg'] as num).toDouble(),
          rpg: (j['rpg'] as num).toDouble(),
          spg: (j['spg'] as num).toDouble(),
          bpg: (j['bpg'] as num).toDouble(),
          personalitytype: j['personalitytype'] as int,
          traits: Map<String, int>.from(j['traits'] as Map),
          committed: j['committed'] as int,
        )
        ..natrank = j['natrank'] as int
        ..posrank = j['posrank'] as int
        ..stateRank = j['stateRank'] as int
        ..transferPlayer = (j['transferPlayer'] as int?) ?? -1
        ..transferFrom = (j['transferFrom'] as int?) ?? -1
        ..transferStars = (j['transferStars'] as int?) ?? 0;
}
