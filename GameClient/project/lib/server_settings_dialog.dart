import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ServerSettingsDialog extends StatefulWidget {
  const ServerSettingsDialog({
    super.key,
    required this.url,
    required this.onSave,
  });

  final Uri url;
  final Future<void> Function(Uri) onSave;

  @override
  State<ServerSettingsDialog> createState() => _ServerSettingsDialogState();
}

class _ServerSettingsDialogState extends State<ServerSettingsDialog> {
  static final _hostnameLabel = RegExp(
    r'^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$',
  );
  static final _numericHost = RegExp(r'^[0-9.]+$');
  static final _portDigits = RegExp(r'^[0-9]{1,5}$');

  final _form = GlobalKey<FormState>();
  late final _host = TextEditingController(text: widget.url.host);
  late final _port = TextEditingController(text: widget.url.port.toString());
  bool _saving = false;
  String? _saveError;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  String? _parseHost(String value) {
    final host = value.trim();
    final address = host.startsWith('[') && host.endsWith(']')
        ? host.substring(1, host.length - 1)
        : host;
    final ip = InternetAddress.tryParse(address);
    if (ip != null) return ip.address;

    if (host.length > 253 || _numericHost.hasMatch(host)) return null;
    final name = host.endsWith('.') ? host.substring(0, host.length - 1) : host;
    return name.split('.').every(_hostnameLabel.hasMatch) ? host : null;
  }

  int? _parsePort(String value) {
    final text = value.trim();
    if (!_portDigits.hasMatch(text)) return null;
    final port = int.parse(text);
    return port >= 1 && port <= 65535 ? port : null;
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;

    final url = widget.url.replace(
      host: _parseHost(_host.text),
      port: _parsePort(_port.text),
    );
    if (url == widget.url) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await widget.onSave(url);
    } on PlatformException {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = '保存失败，请重试。';
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: const Text('服务器设置'),
        scrollable: true,
        content: SizedBox(
          width: 320,
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _host,
                  enabled: !_saving,
                  autofocus: true,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'IP 地址或主机名',
                    hintText: '192.168.1.10',
                  ),
                  validator: (value) => _parseHost(value ?? '') == null
                      ? '请输入有效的 IP 地址或主机名'
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _port,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(labelText: '端口'),
                  onFieldSubmitted: (_) => _save(),
                  validator: (value) => _parsePort(value ?? '') == null
                      ? '请输入 1 到 65535 之间的端口'
                      : null,
                ),
                if (_saveError != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _saveError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '正在保存…' : '保存'),
          ),
        ],
      ),
    );
  }
}
