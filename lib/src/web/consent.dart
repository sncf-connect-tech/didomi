import 'dart:js_interop';

import 'didomi_js.dart';

/// Convert only the fields understood by the Flutter entities. In particular,
/// the Web SDK can use uppercase regulation names and omit redundant IDs.
Map<String, Object?> currentStatus(DidomiJs sdk) {
  final raw = sdk.getCurrentUserStatus().dartify() as Map;
  return {
    'purposes': _statuses(raw['purposes'] as Map),
    'vendors': _statuses(raw['vendors'] as Map),
    'regulation': (raw['regulation'] as String?)?.toLowerCase(),
    for (final key in const [
      'user_id',
      'created',
      'updated',
      'consent_string',
      'addtl_consent',
      'gpp_string',
      'didomi_dcs',
    ])
      key: raw[key],
  };
}

Map<String, Object> _statuses(Map raw) => {
      for (final entry in raw.entries)
        entry.key.toString(): {
          'id': entry.key.toString(),
          'enabled': entry.value['enabled'] as bool,
        },
    };

// JS numbers can become doubles on Wasm. Keep integral IDs identical across
// compilers without changing string IDs such as "0012".
String _idString(Object id) => id is double && id == id.truncateToDouble() ? id.toInt().toString() : id.toString();

/// A Web vendor's `id` may be numeric or prefixed. The consent APIs take
/// the unprefixed Didomi ID, not that network-specific identifier.
List<Map<String, Object?>> requiredVendors(DidomiJs sdk) {
  final vendors = sdk.getRequiredVendors().dartify() as List;
  return [
    for (final vendor in vendors)
      {
        'id': vendor['didomiId'] as String,
        'name': vendor['name'],
        'policyUrl': vendor['policyUrl'],
        'namespaces': {
          'num': vendor['namespaces']?['num'],
          if (vendor['namespace'] == 'iab' && vendor['id'] != null) 'iab2': _idString(vendor['id']),
        },
        for (final key in const [
          'purposeIds',
          'legIntPurposeIds',
          'featureIds',
          'flexiblePurposeIds',
          'specialPurposeIds',
          'specialFeatureIds',
        ])
          key: (vendor[key] as List? ?? const []).map((id) => _idString(id)).toList(),
      },
  ];
}

bool commitTransaction(DidomiJs sdk, Map arguments) {
  final transaction = sdk.openCurrentUserStatusTransaction();
  void apply(String key, void Function(JSArray<JSString>) stage) {
    final ids = arguments[key] as List;
    if (ids.isNotEmpty) {
      stage(ids.map((id) => (id as String).toJS).toList().toJS);
    }
  }

  apply('enabledPurposes', (ids) => transaction.enablePurposes(ids));
  apply('disabledPurposes', (ids) => transaction.disablePurposes(ids));
  apply('enabledVendors', (ids) => transaction.enableVendors(ids));
  apply('disabledVendors', (ids) => transaction.disableVendors(ids));
  return transaction.commit();
}
