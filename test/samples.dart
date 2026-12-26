import 'package:tessera/core/bytes.dart';
import 'package:tessera/core/ndef.dart';

/// Readings as the Android side gives them.

final Map<String, dynamic> ntag = {
  'id': '04a1b2c3d4e5f6', 'techs': ['NfcA', 'MifareUltralight', 'Ndef'], 'sak': 0, 'atqa': '4400', 'version': '0004040201001103', 'ultralight': 1, 'ms': 84, //
  'ndef': {
    'raw': hex(encodeNdef([uriRecord('https://sbb.ch'), wifiRecord('Alpenblick', 'edelweiss')])),
    'max': 492,
    'writable': true,
    'canLock': true,
    'type': 'org.nfcforum.ndef.type2',
  },
  'formatable': false,
  'memory': {'size': 4, 'data': '04a1b20fc3d4e5f600480000e1103e00' * 6},
};

/// A transport card that has run out: a DESFire that says no more than its make and its serial number.
final Map<String, dynamic> swiss = {
  'id': '04512492b23a80', 'techs': ['IsoDep', 'NfcA'], 'sak': 0x20, 'atqa': '4403', 'hist': '80', 'formatable': false, 'ms': 61, //
  'desfire': {
    'version': '04010112001805040101010018050451',
    'apps': ['f48120', '4f5931'],
    'files': <String, dynamic>{},
  },
};

final Map<String, dynamic> closedBank = {
  'id': '08a3f21c', 'techs': ['IsoDep', 'NfcA'], 'sak': 0x20, 'atqa': '0400', 'hist': '0073c84013009000', 'formatable': false, 'ms': 212, //
  'apps': <dynamic>[], 'bank': {'aid': 'a0000000041010', 'label': 'DEBIT MASTERCARD', 'print': 'b7c1fa90de55a1c2f0e4ab6d'},
};

final Map<String, dynamic> skiPass = {
  'id': '7f3c21a5000104e0',
  'techs': ['NfcV'],
  'dsfid': 0,
  'vInfo': '000f7f3c21a5000104e000003f0301',
  'formatable': false,
  'ms': 40,
};

final Map<String, dynamic> tmoney = {
  'id': '12345678', 'techs': ['IsoDep', 'NfcA'], 'sak': 0x20, 'atqa': '0400', 'hist': '', 'formatable': false, 'ms': 233, //
  'apps': [
    {
      'aid': 'd4100000030001',
      'fci': '6f31b02f0010010810100300001234560319835994201607272021072601000007a120d0000000000000000000000000000000',
      'balance': '000044f2', //
      'log': [
        '012c000044f200000008000034bc07200900200191370003b5422016121111262700000000000000000000000000',
        '012c000079ae00000007000000640720090020006928000ecf202016120918332400000000000000200458080000',
        '012c00007a1200000006000004e20720090020003558001096132016120917511200000000000000300188050000',
        '012c00007ef400000005000034bc0720090020045808000044ab2016120819383600000000000000000000000000',
        '022c0000b3b0000000040000b3b0072009003001880500003efeffffffffffffffffffffffffffffffffffffffff',
      ],
    },
  ],
};

/// Made up after the format: a ride, a drink from a machine, and money put on the card.
final Map<String, dynamic> suica = {
  'id': '0101031234567890', 'techs': ['NfcF'], 'pmm': '100b4b428485d0ff', 'system': '0003', 'formatable': false, 'ms': 190, //
  'felica': [
    {
      'code': 3, 'services': [0x48, 0x4a, 0x90f, 0x1808, 0x180a, 0x18c8], //
      'blocks': {
        '090f': ['16010002356325062508${'1c07'}00000100', 'c8460000${'3563'}4520${'0000'}${'d007'}00000200', '08020000356201010000${'5208'}00000300'],
      },
    },
  ],
};

/// The same make of card from an issuer that left the free memory open.
final Map<String, dynamic> openCard = {
  ...swiss,
  'id': '04512492b23a81',
  'desfire': {...swiss['desfire'] as Map<String, dynamic>, 'room': 2272},
};
