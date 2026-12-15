import 'package:didomi_sdk/didomi_sdk.dart';
import 'package:didomi_sdk/entities/current_user_status.dart';
import 'package:didomi_sdk/events/event_listener.dart';
import 'package:didomi_sdk/parameters/didomi_initialize_parameters.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'widgets/get_required_vendors.dart';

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
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      // The API key in the Web tag takes precedence over this mobile parameter.
      await DidomiSdk.initializeWithParameters(DidomiInitializeParameters(apiKey: ''));
      await DidomiSdk.setupUI();
      if (await DidomiSdk.isReady) {
        await _refresh();
      }
    } on PlatformException catch (error) {
      _showError(error.message ?? error.code);
    }
  }

  void _showError(String message) {
    if (mounted) {
      setState(() => _error = message);
    }
  }

  Future<void> _refresh() async {
    try {
      final status = await DidomiSdk.currentUserStatus;
      if (mounted) {
        setState(() {
          _status = status;
          _error = null;
        });
      }
    } on PlatformException catch (error) {
      _showError(error.message ?? error.code);
    }
  }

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
                  onPressed: () => DidomiSdk.showPreferences(),
                  child: const Text('Manage consent'),
                ),
                TextButton(
                  onPressed: () async {
                    await DidomiSdk.reset();
                    await _refresh();
                  },
                  child: const Text('Reset consent'),
                ),
                GetRequiredVendors(),
                const Text('Purposes'),
                for (final purpose in status.purposes!.values)
                  ListTile(title: Text(purpose.id), trailing: Text(purpose.enabled ? 'Enabled' : 'Disabled')),
                const Text('Vendors'),
                for (final vendor in status.vendors!.values)
                  ListTile(title: Text(vendor.id), trailing: Text(vendor.enabled ? 'Enabled' : 'Disabled')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
