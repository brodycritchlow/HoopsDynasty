/// model/player.dart. Field set and names follow the original `Player(...)` constructor
/// (87 named arguments, recovered from the call-site arguments descriptor).
class Player {
  Player({
    required this.id,
    required this.name,
    required this.firstname,
    required this.lastname,
    required this.suffixname,
    required this.schoolid,
    required this.jersey,
    required this.position,
    required this.positionid,
    required this.grade,
    required this.gradeid,
    required this.height,
    required this.weight,
    required this.appearance,
    this.minutes = 0,
    this.legacy = 0,
    this.xp = 0,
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
    required this.pro,
    this.awards = '',
    this.injury = 0,
    this.injurytype = 0,
    required this.personalitytype,
    this.lineup = 0,
    this.role = 0,
    required this.usage,
    this.onScholarship = 1,
    required this.homestate,
    required this.hometown,
    this.natrank = 0,
    this.posrank = 0,
    this.staterank = 0,
    required this.loyalty,
    required this.iq,
    required this.discipline,
    required this.ethic,
    required this.hype,
    required this.morale,
    required this.clutch,
    required this.leadership,
    required this.confidence,
    this.fatigue = 0,
    required this.stamina,
    required this.durability,
  });

  int id;
  String name, firstname, lastname, suffixname;
  int schoolid;
  String jersey;
  String position;
  int positionid;
  String grade;
  int gradeid;
  String height; // inches, stored as text like the original
  String weight;
  String appearance; // "skin_hair_style_facial"
  int minutes; // planned minutes per game (depth chart)
  int legacy;
  int xp;
  int archetype;
  int overall, offense, defense;
  int sho, ins, mid, tpt, drb, pas, reb, ped, ind, stl, blk;
  int pot, pro;

  // season totals (ssn*) and career totals (car*)
  int ssnp = 0, ssna = 0, ssnr = 0, ssns = 0, ssnb = 0, ssnt = 0, ssnm = 0;
  int ssnfga = 0, ssnfgm = 0, ssntpa = 0, ssntpm = 0, ssnfta = 0, ssnftm = 0, ssng = 0;
  int carp = 0, cara = 0, carr = 0, cars = 0, carb = 0, cart = 0, carm = 0;
  int carfga = 0, carfgm = 0, cartpa = 0, cartpm = 0, carfta = 0, carftm = 0, carg = 0;

  String awards;
  int injury, injurytype, personalitytype;
  int lineup; // depth: 1 starter, 2 backup, 3 third string
  int role; // lineup slot 1..5
  int usage;
  int onScholarship;
  String homestate, hometown;
  int natrank, posrank, staterank;
  int loyalty, iq, discipline, ethic, hype, morale, clutch, leadership, confidence;
  int fatigue, stamina, durability;

  int get heightInches => int.parse(height);

  /// Same keys as the original Player.toJson.
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'firstname': firstname,
    'lastname': lastname,
    'suffixname': suffixname,
    'schoolid': schoolid,
    'jersey': jersey,
    'position': position,
    'positionid': positionid,
    'grade': grade,
    'gradeid': gradeid,
    'height': height,
    'weight': weight,
    'appearance': appearance,
    'minutes': minutes,
    'legacy': legacy,
    'xp': xp,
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
    'pro': pro,
    'ssnp': ssnp,
    'ssna': ssna,
    'ssnr': ssnr,
    'ssns': ssns,
    'ssnb': ssnb,
    'ssnt': ssnt,
    'ssnm': ssnm,
    'ssnfga': ssnfga,
    'ssnfgm': ssnfgm,
    'ssntpa': ssntpa,
    'ssntpm': ssntpm,
    'ssnfta': ssnfta,
    'ssnftm': ssnftm,
    'ssng': ssng,
    'carp': carp,
    'cara': cara,
    'carr': carr,
    'cars': cars,
    'carb': carb,
    'cart': cart,
    'carm': carm,
    'carfga': carfga,
    'carfgm': carfgm,
    'cartpa': cartpa,
    'cartpm': cartpm,
    'carfta': carfta,
    'carftm': carftm,
    'carg': carg,
    'awards': awards,
    'injury': injury,
    'injurytype': injurytype,
    'personalitytype': personalitytype,
    'lineup': lineup,
    'role': role,
    'usage': usage,
    'onScholarship': onScholarship,
    'homestate': homestate,
    'hometown': hometown,
    'natrank': natrank,
    'posrank': posrank,
    'staterank': staterank,
    'loyalty': loyalty,
    'iq': iq,
    'discipline': discipline,
    'ethic': ethic,
    'hype': hype,
    'morale': morale,
    'clutch': clutch,
    'leadership': leadership,
    'confidence': confidence,
    'fatigue': fatigue,
    'stamina': stamina,
    'durability': durability,
  };

  factory Player.fromJson(Map<String, dynamic> j) {
    final p = Player(
      id: j['id'] as int,
      name: j['name'] as String,
      firstname: j['firstname'] as String,
      lastname: j['lastname'] as String,
      suffixname: j['suffixname'] as String,
      schoolid: j['schoolid'] as int,
      jersey: j['jersey'] as String,
      position: j['position'] as String,
      positionid: j['positionid'] as int,
      grade: j['grade'] as String,
      gradeid: j['gradeid'] as int,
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
      pro: j['pro'] as int,
      personalitytype: j['personalitytype'] as int,
      usage: j['usage'] as int,
      homestate: j['homestate'] as String,
      hometown: j['hometown'] as String,
      loyalty: j['loyalty'] as int,
      iq: j['iq'] as int,
      discipline: j['discipline'] as int,
      ethic: j['ethic'] as int,
      hype: j['hype'] as int,
      morale: j['morale'] as int,
      clutch: j['clutch'] as int,
      leadership: j['leadership'] as int,
      confidence: j['confidence'] as int,
      stamina: j['stamina'] as int,
      durability: j['durability'] as int,
      minutes: j['minutes'] as int,
      legacy: j['legacy'] as int,
      xp: j['xp'] as int,
      awards: j['awards'] as String,
      injury: j['injury'] as int,
      injurytype: j['injurytype'] as int,
      lineup: j['lineup'] as int,
      role: j['role'] as int,
      onScholarship: j['onScholarship'] as int,
      natrank: j['natrank'] as int,
      posrank: j['posrank'] as int,
      staterank: j['staterank'] as int,
      fatigue: j['fatigue'] as int,
    );
    p
      ..ssnp = j['ssnp'] as int
      ..ssna = j['ssna'] as int
      ..ssnr = j['ssnr'] as int
      ..ssns = j['ssns'] as int
      ..ssnb = j['ssnb'] as int
      ..ssnt = j['ssnt'] as int
      ..ssnm = j['ssnm'] as int
      ..ssnfga = j['ssnfga'] as int
      ..ssnfgm = j['ssnfgm'] as int
      ..ssntpa = j['ssntpa'] as int
      ..ssntpm = j['ssntpm'] as int
      ..ssnfta = j['ssnfta'] as int
      ..ssnftm = j['ssnftm'] as int
      ..ssng = j['ssng'] as int
      ..carp = j['carp'] as int
      ..cara = j['cara'] as int
      ..carr = j['carr'] as int
      ..cars = j['cars'] as int
      ..carb = j['carb'] as int
      ..cart = j['cart'] as int
      ..carm = j['carm'] as int
      ..carfga = j['carfga'] as int
      ..carfgm = j['carfgm'] as int
      ..cartpa = j['cartpa'] as int
      ..cartpm = j['cartpm'] as int
      ..carfta = j['carfta'] as int
      ..carftm = j['carftm'] as int
      ..carg = j['carg'] as int;
    return p;
  }
}
