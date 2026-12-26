/// A bank or a wallet in Ethiopia. [code] is only there where the bank itself gives it on its own pages (December
/// 2026). For the others it is typed in, because a wrong one would lead to somebody else's menu.
class Bank {
  const Bank(this.id, this.name, this.short, this.palette, [this.code = '']);
  final String id, name, short, code;

  /// The colour of the card that is closest to the bank's own.
  final int palette;
}

const banks = [
  Bank('cbe', 'Commercial Bank of Ethiopia', 'CBE', 3, '*889#'),
  Bank('telebirr', 'telebirr', 'telebirr', 1, '*127#'),
  Bank('boa', 'Bank of Abyssinia', 'Abyssinia', 4, '*815#'),
  Bank('awash', 'Awash Bank', 'Awash', 0, '*901#'),
  Bank('dashen', 'Dashen Bank', 'Dashen', 5, '*996#'),
  Bank('cbebirr', 'CBE Birr', 'CBE Birr', 7, '*847#'),
  Bank('mpesa', 'M-PESA', 'M-PESA', 2, '*733#'),
  Bank('zemen', 'Zemen Bank', 'Zemen', 0),
  Bank('wegagen', 'Wegagen Bank', 'Wegagen', 4),
  Bank('hibret', 'Hibret Bank', 'Hibret', 5),
  Bank('nib', 'Nib International Bank', 'Nib', 0),
  Bank('bunna', 'Bunna Bank', 'Bunna', 6),
  Bank('coop', 'Cooperative Bank of Oromia', 'Coopbank', 5, '*841#'),
  Bank('oromia', 'Oromia Bank', 'Oromia', 0),
  Bank('berhan', 'Berhan Bank', 'Berhan', 4),
  Bank('abay', 'Abay Bank', 'Abay', 1),
  Bank('enat', 'Enat Bank', 'Enat', 7),
  Bank('lion', 'Lion International Bank', 'Lion', 4),
  Bank('addis', 'Addis International Bank', 'Addis Bank', 5),
  Bank('global', 'Global Bank Ethiopia', 'Global', 1),
  Bank('amhara', 'Amhara Bank', 'Amhara', 0),
  Bank('tsedey', 'Tsedey Bank', 'Tsedey', 2),
  Bank('siinqee', 'Siinqee Bank', 'Siinqee', 2),
  Bank('tsehay', 'Tsehay Bank', 'Tsehay', 4),
  Bank('ahadu', 'Ahadu Bank', 'Ahadu', 3),
  Bank('hijra', 'Hijra Bank', 'Hijra', 5),
  Bank('zamzam', 'ZamZam Bank', 'ZamZam', 2),
  Bank('shabelle', 'Shabelle Bank', 'Shabelle', 1),
  Bank('gadaa', 'Gadaa Bank', 'Gadaa', 0),
  Bank('goh', 'Goh Betoch Bank', 'Goh Betoch', 0),
  Bank('siket', 'Siket Bank', 'Siket', 1),
  Bank('ebirr', 'E-Birr', 'E-Birr', 5),
  Bank('hellocash', 'HelloCash', 'HelloCash', 0),
];

Bank? bankOf(String? id) => banks.where((b) => b.id == id).firstOrNull;

/// A code for the dialler: digits between stars, with a hash at the end, or a plain number.
bool isCode(String s) => RegExp(r'^(\*\d{2,5}(\*\d+)*#|\+?\d{3,15})$').hasMatch(s.replaceAll(' ', ''));
