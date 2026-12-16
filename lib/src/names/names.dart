/// Unit and section names (decisions 260, 261; UNIT-45, UNIT-46): what a
/// player may give, and the names drawn for the rest. The bounds below
/// limit what a player types and what a section's row holds, they are no
/// game number, so they live here rather than in the plan's data.
library;

import 'dart:convert';

/// The longest name a player gives a unit or a section, once trimmed
/// (Q-UNIT-34).
const maxNameLength = 24;

/// The longest unit ID a name is given to: a commander's is his section's
/// ID and `-commander`, 42 characters.
const maxUnitIdLength = 64;

/// The most units a section names: past them, a new name is refused, so
/// a section's row stays small (every player of the battle reads it).
const maxUnitNames = 200;

/// [name] trimmed, null for an empty one (the drawn name comes back), or
/// throws a [FormatException] for a name longer than [maxNameLength] once
/// trimmed, or holding a control or a format character (Q-UNIT-34): a
/// bidirectional override or a zero-width mark would reorder or hide the
/// text every player reads.
String? checkedName(String name) {
  final trimmed = name.trim();
  if (trimmed.length > maxNameLength) {
    throw const FormatException('name too long');
  }
  if (trimmed.runes.any(_isHidden)) {
    throw const FormatException('control or format character in name');
  }
  return trimmed.isEmpty ? null : trimmed;
}

/// Whether [rune] is a control character (Cc) or one of the format
/// characters (Cf) that change how text shows: the soft hyphen, the Arabic
/// letter mark, the zero-width marks and joiners, the bidirectional
/// embeddings, overrides and isolates, the invisible operators, the
/// byte-order mark and the interlinear annotations.
bool _isHidden(int rune) =>
    rune < 0x20 ||
    (rune >= 0x7f && rune < 0xa0) ||
    rune == 0xad ||
    rune == 0x61c ||
    (rune >= 0x200b && rune <= 0x200f) ||
    (rune >= 0x202a && rune <= 0x202e) ||
    (rune >= 0x2060 && rune <= 0x206f) ||
    rune == 0xfeff ||
    (rune >= 0xfff9 && rune <= 0xfffb);

/// The FNV-1a 32-bit hash of [text]'s UTF-8 bytes: the same on the VM and
/// on the web (`String.hashCode` is not). Each step stays under 2^53, so
/// the web computes it exactly.
int stableHash(String text) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(text)) {
    hash ^= byte;
    // hash × 0x01000193 (2^24 + 0x193), modulo 2^32.
    hash = (hash * 0x193 + (hash % 0x100) * 0x1000000) % 0x100000000;
  }
  return hash;
}

/// The name drawn for the unit [unitId] (decision 260, UNIT-45): picked
/// from fixed surnames by its ID, so every device draws the same one.
String drawnUnitName(String unitId) =>
    _unitNames[stableHash(unitId) % _unitNames.length];

/// The name drawn for the section [sectionId] (decision 261, UNIT-46):
/// picked from fixed call signs by its ID.
String drawnSectionName(String sectionId) =>
    _sectionNames[stableHash(sectionId) % _sectionNames.length];

/// Short surnames from many countries.
const _unitNames = [
  'Abara',
  'Adler',
  'Aguilar',
  'Ahmadi',
  'Albrecht',
  'Alves',
  'Amari',
  'Andersen',
  'Arnaud',
  'Asante',
  'Bakker',
  'Balogun',
  'Barros',
  'Bauer',
  'Becker',
  'Belmonte',
  'Benali',
  'Berg',
  'Bianchi',
  'Blanc',
  'Boateng',
  'Bondarenko',
  'Brandt',
  'Brennan',
  'Brun',
  'Caruso',
  'Castro',
  'Chen',
  'Costa',
  'Cruz',
  'Dahl',
  'Dang',
  'Delacroix',
  'Diallo',
  'Dimitrov',
  'Dubois',
  'Duarte',
  'Eklund',
  'Esposito',
  'Evans',
  'Faure',
  'Ferreira',
  'Fischer',
  'Fontaine',
  'Fournier',
  'Garnier',
  'Gauthier',
  'Girard',
  'Gomez',
  'Greco',
  'Haas',
  'Hakimi',
  'Halvorsen',
  'Hansen',
  'Hartmann',
  'Hayashi',
  'Herrera',
  'Hoang',
  'Horvat',
  'Hughes',
  'Ibrahim',
  'Ivanov',
  'Jansen',
  'Jensen',
  'Jovanovic',
  'Kaminski',
  'Kang',
  'Kaur',
  'Keller',
  'Kim',
  'Klein',
  'Koch',
  'Kovac',
  'Kowalski',
  'Kruger',
  'Laine',
  'Lambert',
  'Larsen',
  'Laurent',
  'Lebrun',
  'Leclerc',
  'Lefebvre',
  'Lemaire',
  'Leone',
  'Lindqvist',
  'Lopez',
  'Lund',
  'Lutz',
  'Mahler',
  'Maier',
  'Marchand',
  'Marin',
  'Martel',
  'Mazur',
  'Meier',
  'Mendes',
  'Mercier',
  'Meyer',
  'Moreau',
  'Morel',
  'Moretti',
  'Mori',
  'Murphy',
  'Nagy',
  'Navarro',
  'Ndiaye',
  'Nguyen',
  'Nielsen',
  'Novak',
  'Nowak',
  'Obi',
  'Okafor',
  'Oliveira',
  'Olsen',
  'Ortiz',
  'Owusu',
  'Park',
  'Pereira',
  'Perrin',
  'Petit',
  'Petrov',
  'Picard',
  'Pinto',
  'Popescu',
  'Quinn',
  'Ramos',
  'Reyes',
  'Richter',
  'Rinaldi',
  'Rios',
  'Rivera',
  'Roche',
  'Romano',
  'Rossi',
  'Roux',
  'Sall',
  'Sanchez',
  'Santos',
  'Sato',
  'Schmidt',
  'Schneider',
  'Silva',
  'Singh',
  'Sokolov',
  'Sorensen',
  'Suzuki',
  'Szabo',
  'Takahashi',
  'Tanaka',
  'Tavares',
  'Toure',
  'Tran',
  'Ueda',
  'Ulrich',
  'Valente',
  'Varga',
  'Vasquez',
  'Vidal',
  'Vogel',
  'Volkov',
  'Wagner',
  'Walsh',
  'Weber',
  'Wolf',
  'Wong',
  'Yamada',
  'Yilmaz',
  'Young',
  'Zanetti',
  'Zhang',
  'Ziegler',
  'Zubiri',
];

/// Call signs.
const _sectionNames = [
  'Albatross',
  'Anvil',
  'Arrow',
  'Aspen',
  'Badger',
  'Basalt',
  'Bastion',
  'Beacon',
  'Bison',
  'Blizzard',
  'Boulder',
  'Bramble',
  'Buckler',
  'Canyon',
  'Cedar',
  'Cinder',
  'Cobalt',
  'Comet',
  'Condor',
  'Copper',
  'Cougar',
  'Coyote',
  'Crow',
  'Cyclone',
  'Dagger',
  'Delta',
  'Dune',
  'Eagle',
  'Ember',
  'Falcon',
  'Fjord',
  'Flint',
  'Forge',
  'Fox',
  'Frost',
  'Gale',
  'Glacier',
  'Granite',
  'Griffin',
  'Halberd',
  'Harbor',
  'Hawk',
  'Heron',
  'Hornet',
  'Hurricane',
  'Ibex',
  'Iron',
  'Jackal',
  'Jaguar',
  'Javelin',
  'Juniper',
  'Kestrel',
  'Lancer',
  'Lantern',
  'Lynx',
  'Magpie',
  'Mammoth',
  'Marlin',
  'Meteor',
  'Mistral',
  'Monsoon',
  'Moose',
  'Nomad',
  'Oak',
  'Obsidian',
  'Onyx',
  'Orca',
  'Osprey',
  'Otter',
  'Panther',
  'Pike',
  'Pine',
  'Puma',
  'Quarry',
  'Raven',
  'Ridge',
  'Rook',
  'Saber',
  'Sentinel',
  'Sequoia',
  'Shale',
  'Sparrow',
  'Spruce',
  'Stag',
  'Steel',
  'Storm',
  'Summit',
  'Talon',
  'Thistle',
  'Thunder',
  'Tundra',
  'Typhoon',
  'Viper',
  'Vulcan',
  'Walrus',
  'Willow',
  'Wolverine',
  'Yew',
  'Zephyr',
  'Zinc',
];
