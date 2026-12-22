// Copyright 2026 Universität Leipzig
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:road_quality_tracker/services/device_meta_service.dart';
import 'package:road_quality_tracker/services/run_logger.dart';
import 'package:road_quality_tracker/services/url_routes.dart';
import '../services/version_update.dart';
import '../config/history_config.dart';
import '../config/settings_keys.dart';
import '../utils/app_log.dart';
import '../utils/basic_auth.dart';

class SettingsPage extends StatefulWidget {
  final RunLogger logger;
  const SettingsPage({super.key, required this.logger});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _log = AppLog('Settings');
  static const _connectionCheckTimeout = Duration(seconds: 30);

  HttpClient? _connectionClient;

  late RunLogger logger;
  final TextEditingController serverUrlController = TextEditingController();
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final storage = FlutterSecureStorage();

  bool _connectionSuccess = false;
  bool _showErrorColor = false;
  bool _isRequesting = false;
  bool _showPassword = false;

  String _originalServerUrl = '';
  String _originalUsername = '';
  String _originalPassword = '';
  bool _hasChanged = false;
  bool _checkingUpdate = false;

  PackageInfo? packageInfo;

  bool sendDeviceHash = false;
  bool sendDeviceInfo = false;
  bool _originalSendDeviceHash = false;
  bool _originalSendDeviceInfo = false;

  String? _deviceHash;

  @override
  void initState() {
    super.initState();
    logger = widget.logger;
    loadCredentials();
    loadPackageInfo();
    loadDeviceSettings();
    loadDeviceHash();
    _checkForChanges();
  }

  @override
  void dispose() {
    _closeConnectionClient();
    serverUrlController.dispose();
    usernameController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> loadDeviceHash() async {
    final savedHash = await storage.read(key: SettingsKeys.deviceHash);
    if (!mounted) return;
    _deviceHash = savedHash;

    String? alreadyUpdatedStr = await storage.read(
      key: SettingsKeys.deviceHashVersion2,
    );
    if (!mounted) return;
    bool alreadyUpdated = alreadyUpdatedStr == 'true';

    if (_deviceHash == null || !alreadyUpdated) {
      final hash = await DeviceMetaService.generateDeviceHash();
      await storage.write(key: SettingsKeys.deviceHash, value: hash);
      await storage.write(key: SettingsKeys.deviceHashVersion2, value: 'true');
      if (!mounted) return;
      setState(() {
        _deviceHash = hash;
      });
    } else {
      setState(() {});
    }
  }

  Future<void> loadDeviceSettings() async {
    final hashVal = await storage.read(key: SettingsKeys.sendDeviceHash);
    if (!mounted) return;
    final infoVal = await storage.read(key: SettingsKeys.sendDeviceInfo);
    if (!mounted) return;

    final currentHash = hashVal == 'true';
    final currentInfo = infoVal == 'true';

    setState(() {
      sendDeviceHash = currentHash;
      sendDeviceInfo = currentInfo;
      _originalSendDeviceHash = currentHash;
      _originalSendDeviceInfo = currentInfo;
    });

    _checkForChanges();
  }

  Future<void> saveDeviceSettings({
    required bool shareHash,
    required bool shareInfo,
  }) async {
    await storage.write(
      key: SettingsKeys.sendDeviceHash,
      value: shareHash.toString(),
    );
    await storage.write(
      key: SettingsKeys.sendDeviceInfo,
      value: shareInfo.toString(),
    );
  }

  Future<void> loadPackageInfo() async {
    var packageInfos = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      packageInfo = packageInfos;
    });
    return;
  }

  Future<void> loadCredentials() async {
    logger.logEvent('[SETTINGS PAGE] Loading Credentials.');
    final serverUrl = await storage.read(key: SettingsKeys.serverUrl) ?? '';
    if (!mounted) return;
    serverUrlController.text = serverUrl;
    final username = await storage.read(key: SettingsKeys.username) ?? '';
    if (!mounted) return;
    usernameController.text = username;
    final password = await storage.read(key: SettingsKeys.password) ?? '';
    if (!mounted) return;
    passwordController.text = password;

    _rememberCredentials();

    serverUrlController.addListener(_checkForChanges);
    usernameController.addListener(_checkForChanges);
    passwordController.addListener(_checkForChanges);

    _hasChanged = false;
    _checkForChanges();
  }

  /// Records current field values for subsequent change detection.
  void _rememberCredentials() {
    _originalServerUrl = serverUrlController.text;
    _originalUsername = usernameController.text;
    _originalPassword = passwordController.text;
  }

  void _checkForChanges() {
    final trimmedServerUrl = serverUrlController.text.trim();
    final trimmedUsername = usernameController.text.trim();
    final password = passwordController.text;

    final connectionChanged =
        trimmedServerUrl != _originalServerUrl.trim() ||
        trimmedUsername != _originalUsername.trim() ||
        password != _originalPassword;

    final metadataChanged =
        sendDeviceHash != _originalSendDeviceHash ||
        sendDeviceInfo != _originalSendDeviceInfo;

    final changed = connectionChanged || metadataChanged;

    if (changed != _hasChanged) {
      setState(() {
        _hasChanged = changed;
      });
    }
  }

  Future<void> _checkConnection() async {
    if (_isRequesting) return;
    logger.logEvent('[SETTINGS PAGE] Testing connection after button press.');
    final serverUrl = serverUrlController.text;
    final username = usernameController.text;
    final password = passwordController.text;

    if (serverUrl.isEmpty || username.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            "Please fill out all credentials before connecting.",
          ),
          duration: const Duration(milliseconds: 1500),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    final url = UrlRoutes.httpsEndpoint(
      UrlRoutes.forServer(serverUrl)[SettingsKeys.labelingUrl]!,
    );
    if (url == null) {
      showConnectionError(null, message: UrlRoutes.invalidServerMessage);
      return;
    }

    _log.debug('Checking server connection.');
    setState(() {
      _isRequesting = true;
    });
    try {
      final client = HttpClient()..connectionTimeout = _connectionCheckTimeout;
      _connectionClient = client;
      final status = await _sendConnectionCheck(
        client,
        url,
        username,
        password,
      ).timeout(_connectionCheckTimeout);
      if (!mounted) return;
      if (status < 200 || status >= 300) {
        _log.warning('Server rejected the connection check (HTTP $status).');
        showConnectionError(status);
      } else {
        _log.info('Connection check succeeded (HTTP $status).');
        showConnectionSuccess();
      }
    } on TimeoutException {
      if (!mounted) return;
      _log.warning('Connection check timed out.');
      showConnectionError(
        null,
        message: 'Connection check timed out. Please try again.',
      );
    } catch (error) {
      if (!mounted) return;
      _log.error('Connection check failed (${error.runtimeType}).');
      showConnectionError(null);
    } finally {
      _closeConnectionClient();
    }
  }

  Future<int> _sendConnectionCheck(
    HttpClient client,
    Uri url,
    String username,
    String password,
  ) async {
    final request = await client.postUrl(url);
    request.followRedirects = false;
    request.headers
      ..set(HttpHeaders.contentTypeHeader, 'application/json')
      ..set(
        HttpHeaders.authorizationHeader,
        basicAuthHeaderValue(username, password),
      );
    // The labeling endpoint expects JSON. An empty batch writes no records.
    request.add(utf8.encode('{"sessions":[]}'));
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  }

  void _closeConnectionClient() {
    _connectionClient?.close(force: true);
    _connectionClient = null;
  }

  void showConnectionError(int? code, {String? message}) async {
    final newError = message != null || !_showErrorColor;
    setState(() {
      _isRequesting = false;
      _connectionSuccess = false;
      _showErrorColor = true;
    });
    if (newError) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message ??
                (code == null
                    ? 'Connection could not be established.'
                    : 'Connection could not be established. (Code: $code)'),
          ),
          duration: const Duration(milliseconds: 1300),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );

      await Future.delayed(const Duration(milliseconds: 1500));
      if (mounted) {
        setState(() {
          _showErrorColor = false;
        });
      }
    }
  }

  void showUpdateSnackbar(bool? available) {
    if (available == false) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("You're already on the latest version."),
          duration: const Duration(milliseconds: 1500),
          backgroundColor: Colors.green[800],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not check for updates. Please try again.'),
          duration: const Duration(milliseconds: 1500),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  void showConnectionSuccess() async {
    setState(() {
      _isRequesting = false;
      _connectionSuccess = true;
      _showErrorColor = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Connection successful.'),
        duration: const Duration(milliseconds: 1300),
        backgroundColor: Colors.green[800],
      ),
    );
  }

  Future<bool> saveSettings() async {
    logger.logEvent('[SETTINGS PAGE] Saving Settings after button press.');
    final serverUrl = serverUrlController.text;
    final username = usernameController.text;
    final password = passwordController.text;
    final shareHash = sendDeviceHash;
    final shareInfo = sendDeviceInfo;
    final routes = UrlRoutes.forServer(serverUrl);
    try {
      await storage.write(key: SettingsKeys.serverUrl, value: serverUrl);
      await storage.write(key: SettingsKeys.username, value: username);
      await storage.write(key: SettingsKeys.password, value: password);

      // persist concrete API endpoints for HistoryProvider
      await storage.write(
        key: HistoryConfig.tracking.urlKey,
        value: routes[SettingsKeys.trackingUrl],
      );
      await storage.write(
        key: HistoryConfig.labeling.urlKey,
        value: routes[SettingsKeys.labelingUrl],
      );

      await saveDeviceSettings(shareHash: shareHash, shareInfo: shareInfo);
      _log.info('Settings saved.');
      if (!mounted) return true;

      _originalServerUrl = serverUrl;
      _originalUsername = username;
      _originalPassword = password;
      _originalSendDeviceHash = shareHash;
      _originalSendDeviceInfo = shareInfo;

      _checkForChanges();
      return true;
    } catch (error) {
      logger.logWarning('[SETTINGS PAGE] Saving settings failed.');
      _log.error('Could not save settings (${error.runtimeType}).');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surfaceBright,
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 25),
              Text('Settings', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Divider(
                thickness: 1.3,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1,
              ),
            ],
          ),
          toolbarHeight: 70,
        ),
        body: CustomScrollView(
          slivers: [
            SliverList.list(
              children: [_buildConnectionCard(), _buildAdvancedCard(context)],
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _SaveButton(hasChanged: _hasChanged, onPressed: saveSettings),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectionCard() {
    return SettingsCard(
      title: "Connection",
      children: [
        _LoginCredentialsSection(
          serverUrlController: serverUrlController,
          usernameController: usernameController,
          passwordController: passwordController,
          showPassword: _showPassword,
          toggleShowPassword: () {
            setState(() {
              _showPassword = !_showPassword;
            });
          },
        ),
        const SizedBox(height: 15),
        Align(
          alignment: Alignment.centerRight,
          child: _TestConnectionButton(
            isRequesting: _isRequesting,
            connectionSuccess: _connectionSuccess,
            showErrorColor: _showErrorColor,
            onPressed: _checkConnection,
          ),
        ),
        const SizedBox(height: 5),
      ],
    );
  }

  Widget _buildAdvancedCard(BuildContext context) {
    return SettingsCard(
      title: "Advanced",
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            children: [
              const Icon(Icons.fingerprint_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Share device hash'),
                      if (sendDeviceHash && _deviceHash != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Text(
                            "Hash suffix: ${_deviceHash!.substring(_deviceHash!.length - 6)}",
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                    ],
                  ),
                  value: sendDeviceHash,
                  onChanged: (val) {
                    setState(() {
                      sendDeviceHash = val;
                      _checkForChanges();
                    });
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 15),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            children: [
              const Icon(Icons.phone_android_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Share device info'),
                      if (sendDeviceInfo)
                        Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Text(
                            "(Model, Manufacturer, OS Version)",
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                    ],
                  ),
                  value: sendDeviceInfo,
                  onChanged: (val) {
                    setState(() {
                      sendDeviceInfo = val;
                      _checkForChanges();
                    });
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 15),
        Align(
          alignment: Alignment.centerRight,
          child: _CheckUpdateButton(
            checkingUpdate: _checkingUpdate,
            onPressed: () async {
              setState(() => _checkingUpdate = true);
              final available = await AppUpdater.updateAvailable();
              if (!mounted) return;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                available == true
                    ? AppUpdater.showUpdateDialog(context)
                    : showUpdateSnackbar(available);
              });
              if (mounted) setState(() => _checkingUpdate = false);
            },
          ),
        ),
        const SizedBox(height: 5),
      ],
    );
  }
}

class _LoginCredentialsSection extends StatelessWidget {
  final TextEditingController serverUrlController;
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool showPassword;
  final VoidCallback toggleShowPassword;

  const _LoginCredentialsSection({
    required this.serverUrlController,
    required this.usernameController,
    required this.passwordController,
    required this.showPassword,
    required this.toggleShowPassword,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            children: [
              const Icon(Icons.cloud_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: serverUrlController,
                  decoration: const InputDecoration(
                    labelText: 'Server URL',
                    hintText: 'https://',
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            children: [
              const Icon(Icons.person_outline),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: usernameController,
                  decoration: const InputDecoration(labelText: 'Username'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            children: [
              const Icon(Icons.lock_outline),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: passwordController,
                  obscureText: !showPassword,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    suffixIcon: IconButton(
                      icon: Icon(
                        showPassword ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: toggleShowPassword,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TestConnectionButton extends StatelessWidget {
  final bool isRequesting;
  final bool connectionSuccess;
  final bool showErrorColor;
  final VoidCallback onPressed;

  const _TestConnectionButton({
    required this.isRequesting,
    required this.connectionSuccess,
    required this.showErrorColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon:
          isRequesting
              ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Theme.of(context).colorScheme.primary,
                  ),
                ),
              )
              : Icon(
                connectionSuccess
                    ? Icons.check_circle_outline
                    : showErrorColor
                    ? Icons.link_off
                    : Icons.link,
                color:
                    connectionSuccess
                        ? Colors.green[800]
                        : showErrorColor
                        ? Theme.of(context).colorScheme.error
                        : null,
              ),
      label: const Text('Check connection'),
    );
  }
}

class _CheckUpdateButton extends StatelessWidget {
  final bool checkingUpdate;
  final Future<void> Function() onPressed;

  const _CheckUpdateButton({
    required this.checkingUpdate,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: checkingUpdate ? null : onPressed,
      icon:
          checkingUpdate
              ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
              : const Icon(Icons.system_update),
      label: const Text("Check for app updates"),
    );
  }
}

class _SaveButton extends StatelessWidget {
  final bool hasChanged;
  final Future<bool> Function() onPressed;

  const _SaveButton({required this.hasChanged, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: () async {
        final saved = await onPressed();
        if (!context.mounted || (saved && !hasChanged)) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              saved
                  ? 'Saved changes.'
                  : 'Could not save all settings. Please try again.',
            ),
            duration: const Duration(milliseconds: 1500),
            backgroundColor:
                saved
                    ? Theme.of(context).colorScheme.secondary
                    : Theme.of(context).colorScheme.error,
          ),
        );
      },
      icon: const Icon(Icons.save),
      label: const Text("Save settings"),
      style: ElevatedButton.styleFrom(
        backgroundColor:
            hasChanged
                ? Theme.of(context).colorScheme.surface
                : Theme.of(context).colorScheme.inverseSurface.withAlpha(30),
        foregroundColor:
            hasChanged
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.onSurface.withAlpha(100),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        elevation: hasChanged ? 3 : 0,
      ),
    );
  }
}

class SettingsCard extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final bool initiallyExpanded;

  const SettingsCard({
    super.key,
    required this.title,
    required this.children,
    this.initiallyExpanded = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        elevation: 0.5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: initiallyExpanded,
            tilePadding: const EdgeInsets.symmetric(horizontal: 16),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 5),
            title: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            children: children,
          ),
        ),
      ),
    );
  }
}
