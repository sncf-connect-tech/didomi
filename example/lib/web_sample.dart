import 'package:didomi_sdk/didomi_sdk.dart';
import 'package:didomi_sdk/entities/current_user_status.dart';
import 'package:didomi_sdk/events/event_listener.dart';
import 'package:didomi_sdk/parameters/didomi_initialize_parameters.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'widgets/get_required_purposes.dart';
import 'widgets/get_required_vendors.dart';
import 'widgets/show_hide_notice.dart';
import 'widgets/show_hide_preferences.dart';

/// The Web notice is configured by the tag in web/index.html.
class WebSample extends StatefulWidget {
  @override
  State<WebSample> createState() => _WebSampleState();
}

class _WebSampleState extends State<WebSample> {
  final _listener = EventListener();
  CurrentUserStatus? _status;
  String? _error;

  @override
  void initState() {
    super.initState();
    _listener.onReady = _refresh;
    _listener.onConsentChanged = _refresh;
    _listener.onError = _showError;
    DidomiSdk.addEventListener(_listener);
    _run(_initialize);
  }

  Future<void> _initialize() async {
    // The API key in the Web tag takes precedence over this mobile parameter.
    await DidomiSdk.initializeWithParameters(DidomiInitializeParameters(apiKey: ''));
    await DidomiSdk.setupUI();
    // Returning to this screen after initialization does not emit onReady.
    if (await DidomiSdk.isReady) await _refresh();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on PlatformException catch (error) {
      _showError(error.message ?? error.code);
    }
  }

  void _showError(String message) {
    if (mounted) {
      setState(() => _error = message);
    }
  }

  Future<void> _refresh() => _run(() async {
        final status = await DidomiSdk.currentUserStatus;
        if (mounted) {
          setState(() {
            _status = status;
            _error = null;
          });
        }
      });

  Future<void> _showDetails(String id, {required bool isVendor}) => _run(() async {
        final lines = <String>[];
        if (isVendor) {
          final vendor = await DidomiSdk.getVendor(id);
          if (vendor != null) {
            lines.addAll([
              if (vendor.name != null) vendor.name!,
              if (vendor.namespaces?.iab2 != null) 'IAB: ${vendor.namespaces!.iab2}',
              'Purposes: ${vendor.purposeIds.join(', ')}',
            ]);
          }
        } else {
          final purpose = await DidomiSdk.getPurpose(id);
          if (purpose != null) {
            lines.addAll([
              if (purpose.name != null) purpose.name!,
              purpose.descriptionText ?? 'No translated description provided by the Web SDK.',
            ]);
          }
        }
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(id),
            scrollable: true,
            content: Text(lines.isEmpty ? 'Not found in the current notice.' : lines.join('\n')),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
          ),
        );
      });

  @override
  void dispose() {
    DidomiSdk.removeEventListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return Scaffold(
      appBar: AppBar(title: const Text('Didomi Flutter Web')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              if (_error != null) Text(_error!),
              if (status == null) ...[
                if (_error == null) const Text('Waiting for Didomi…'),
                const Text('Paste your Web notice tag into example/web/index.html and reload the page.'),
              ] else ...[
                Text('Regulation: ${status.regulation}'),
                ElevatedButton(
                  onPressed: () => _run(DidomiSdk.showPreferences),
                  child: const Text('Manage consent'),
                ),
                TextButton(
                  onPressed: () => _run(DidomiSdk.reset),
                  child: const Text('Reset consent'),
                ),
                ExpansionTile(
                  title: const Text('Test notice and preference controls'),
                  children: [ShowHideNotice(), ShowHidePreferences()],
                ),
                GetRequiredPurposes(),
                GetRequiredVendors(),
                const Text('Select a purpose or vendor to see its details.'),
                const Text('Purposes'),
                for (final purpose in status.purposes?.values ?? const <PurposeStatus>[])
                  ListTile(
                    title: Text(purpose.id),
                    trailing: Text(purpose.enabled ? 'Enabled' : 'Disabled'),
                    onTap: () => _showDetails(purpose.id, isVendor: false),
                  ),
                const Text('Vendors'),
                for (final vendor in status.vendors?.values ?? const <VendorStatus>[])
                  ListTile(
                    title: Text(vendor.id),
                    trailing: Text(vendor.enabled ? 'Enabled' : 'Disabled'),
                    onTap: () => _showDetails(vendor.id, isVendor: true),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
