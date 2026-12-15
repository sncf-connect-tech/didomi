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

// The SDK sometimes exposes IAB translation keys instead of display text.
final _iabTextKey = RegExp(r'^(?:purpose|special_feature)_\d+_(?:name|description)$');

String? _purposeText(Object? value, String? language) {
  if (value is Map) {
    final locale = language?.replaceAll('_', '-').toLowerCase();
    final texts = value.map((key, text) => MapEntry(key.toString().toLowerCase(), text));
    value = texts[locale] ?? texts[locale?.split('-').first] ?? texts['en'];
  }
  if (value is! String || value.trim().isEmpty || _iabTextKey.hasMatch(value)) {
    return null;
  }
  return value;
}

/// Resolve lookups from the notice, not the SDK's global purpose catalog.
Iterable<Map<String, String?>> requiredPurposes(DidomiJs sdk) {
  final language = sdk.language;
  final purposes = sdk.getRequiredPurposes().dartify() as List;
  return purposes.map((purpose) => {
        'id': purpose['id'] as String,
        'name': _purposeText(purpose['name'], language),
        'description': _purposeText(purpose['description'], language),
      });
}

List<Map> _vendors(DidomiJs sdk) => (sdk.getRequiredVendors().dartify() as List).cast<Map>();

List<Map<String, Object?>> requiredVendors(DidomiJs sdk) => _vendors(sdk).map(_vendorJson).toList();

String? _iabId(Map vendor) {
  final id = vendor['namespaces']?['iab2'] ?? (vendor['namespace'] == 'iab' ? vendor['id'] : null);
  return id == null ? null : _idString(id);
}

/// Prefer the consent ID over a source ID or an IAB alias of another vendor.
/// JS getVendorById only understands source IDs and can return unrelated vendors.
Map<String, Object?>? requiredVendor(DidomiJs sdk, String id) {
  final vendors = _vendors(sdk);
  final match = vendors.where((v) => v['didomiId'] == id).firstOrNull ??
      vendors.where((v) => v['id'] != null && _idString(v['id']) == id).firstOrNull ??
      vendors.where((v) => _iabId(v) == id).firstOrNull;
  return match == null ? null : _vendorJson(match);
}

Map<String, Object?> _vendorJson(Map vendor) => {
      'id': vendor['didomiId'] as String,
      'name': vendor['name'],
      'policyUrl': vendor['policyUrl'],
      'namespaces': {
        'num': vendor['namespaces']?['num'],
        'iab2': _iabId(vendor),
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
    };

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
