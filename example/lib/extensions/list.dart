import 'package:didomi_sdk/entities/purpose.dart';
import 'package:didomi_sdk/entities/vendor.dart';

const _separator = ", ";

/// List extension.
extension ListPrettyPrint on List<String> {
  /// Extension method used to return readable content.
  String joinToString({String separator = _separator}) => this.join(separator);
}

extension VendorListPrettyPrint on List<Vendor> {
  /// The Web SDK can omit the display name for IAB vendors.
  String joinToString({String separator = _separator}) => map((vendor) {
        final name = vendor.name?.trim();
        return name != null && name.isNotEmpty ? name : vendor.id ?? 'Unknown vendor';
      }).join(separator);
}

extension PurposeListPrettyPrint on List<Purpose> {
  /// Some notices expose only a purpose ID with no localised text.
  String joinToString({String separator = _separator}) =>
      map((purpose) => purpose.name ?? purpose.id ?? 'Unknown purpose').join(separator);
}
