import 'dart:async';
import 'dart:io';

import 'vnstat_service.dart';

class DependencyStatus {
  const DependencyStatus({
    required this.installed,
    this.binaryPath,
    this.version,
  });

  final bool installed;
  final String? binaryPath;
  final String? version;
}

class DependencyException implements Exception {
  const DependencyException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Detects vnStat and installs it without requiring root.
class DependencyService {
  const DependencyService({this.home});

  /// Overrides $HOME (used by tests).
  final String? home;

  String get _home => home ?? Platform.environment['HOME'] ?? '.';
  Directory get _binDir => Directory('$_home/.local/bin');
  File get _configFile => File('$_home/.config/vnstat/vnstat.conf');

  List<String> get _candidates => [
    '${_binDir.path}/vnstat',
    '/usr/local/bin/vnstat',
    '/usr/bin/vnstat',
    '/usr/sbin/vnstat',
  ];

  Future<DependencyStatus> check() async {
    for (final path in _candidates) {
      final status = await _probe(path);
      if (status != null) return status;
    }
    final pathEnv = Platform.environment['PATH'] ?? '';
    for (final dir in pathEnv.split(':')) {
      if (dir.isEmpty) continue;
      final status = await _probe('$dir/vnstat');
      if (status != null) return status;
    }
    return const DependencyStatus(installed: false);
  }

  Future<DependencyStatus?> _probe(String path) async {
    if (!File(path).existsSync()) return null;
    try {
      final result = await Process.run(path, const ['--version']);
      if (result.exitCode == 0) {
        return DependencyStatus(
          installed: true,
          binaryPath: path,
          version: (result.stdout as String).trim(),
        );
      }
    } on ProcessException {
      // Not runnable here; keep looking.
    }
    return null;
  }

  /// Streams human-readable progress while installing.
  Stream<String> install({String? interface}) async* {
    final targetInterface = interface ?? await VnstatService.detectInterface();
    yield 'Target network interface: $targetInterface';

    final id = await _distroId();
    yield 'Detected Linux distribution: ${id ?? 'unknown'}';
    if (id == null) {
      throw const DependencyException(
        'Could not determine the Linux distribution. Please install '
            '"vnstat" with your package manager and restart the app.',
      );
    }
    switch (id) {
      case 'fedora':
      case 'rhel':
      case 'centos':
      case 'rocky':
      case 'almalinux':
        yield* _installWithDnf(targetInterface);
      case 'debian':
      case 'ubuntu':
      case 'linuxmint':
      case 'pop':
        yield* _installWithApt(targetInterface);
      default:
        throw DependencyException(
          'Automatic installation is supported on Fedora/RHEL and '
              'Debian/Ubuntu (detected: $id). Please install "vnstat" with your '
              'package manager and restart the app.',
        );
    }
  }

  Stream<String> _installWithDnf(String targetInterface) async* {
    yield 'Checking required tools (dnf, rpm2cpio, cpio)...';
    for (final tool in const ['dnf', 'rpm2cpio', 'cpio']) {
      if (!await _hasCommand(tool)) {
        throw DependencyException('Missing required command: $tool');
      }
    }

    final tmp = await Directory.systemTemp.createTemp('wifi_usage_vnstat');
    try {
      yield 'Downloading the vnStat package from the Fedora repository...';
      final download = await _shell('dnf download -y vnstat', workDir: tmp.path);
      if (download.exitCode != 0) {
        throw DependencyException(
          'Could not download vnStat:\n${_tail(download.stderr)}',
        );
      }

      final rpm = _findFile(tmp, prefix: 'vnstat-', suffix: '.rpm');
      if (rpm == null) {
        throw const DependencyException('vnStat package was not downloaded.');
      }
      yield 'Extracting ${rpm.uri.pathSegments.last}...';
      final extract = await _shell(
        'rpm2cpio ${_q(rpm.path)} | cpio -idmu',
        workDir: tmp.path,
      );
      if (extract.exitCode != 0) {
        throw DependencyException(
          'Could not extract the package:\n${_tail(extract.stderr)}',
        );
      }

      await _copyBinaries(tmp);
      yield* _setupAndStart(targetInterface);
    } finally {
      try {
        await tmp.delete(recursive: true);
      } catch (_) {}
    }
  }

  Stream<String> _installWithApt(String targetInterface) async* {
    yield 'Checking required tools (apt-get, dpkg-deb)...';
    for (final tool in const ['apt-get', 'dpkg-deb']) {
      if (!await _hasCommand(tool)) {
        throw DependencyException('Missing required command: $tool');
      }
    }

    final tmp = await Directory.systemTemp.createTemp('wifi_usage_vnstat');
    try {
      yield 'Downloading the vnStat package from the apt repository...';
      final download =
      await _shell('apt-get download vnstat', workDir: tmp.path);
      if (download.exitCode != 0) {
        throw DependencyException(
          'Could not download vnStat:\n${_tail(download.stderr)}',
        );
      }

      final deb = _findFile(tmp, prefix: 'vnstat_', suffix: '.deb');
      if (deb == null) {
        throw const DependencyException('vnStat package was not downloaded.');
      }
      yield 'Extracting ${deb.uri.pathSegments.last}...';
      final extract =
      await _shell('dpkg-deb -x ${_q(deb.path)} ${_q(tmp.path)}');
      if (extract.exitCode != 0) {
        throw DependencyException(
          'Could not extract the package:\n${_tail(extract.stderr)}',
        );
      }

      await _copyBinaries(tmp);
      yield* _setupAndStart(targetInterface);
    } finally {
      try {
        await tmp.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _copyBinaries(Directory packageRoot) async {
    final sourceBin = File('${packageRoot.path}/usr/bin/vnstat');
    final sourceDaemon = File('${packageRoot.path}/usr/bin/vnstatd');
    if (!sourceBin.existsSync()) {
      throw const DependencyException(
        'Unexpected package layout: vnstat binary not found.',
      );
    }
    _binDir.createSync(recursive: true);
    final destBin = '${_binDir.path}/vnstat';
    sourceBin.copySync(destBin);
    await _shell('chmod +x ${_q(destBin)}');

    if (sourceDaemon.existsSync()) {
      final destDaemon = '${_binDir.path}/vnstatd';
      sourceDaemon.copySync(destDaemon);
      await _shell('chmod +x ${_q(destDaemon)}');
    }
  }

  Stream<String> _setupAndStart(String targetInterface) async* {
    yield 'Writing vnStat configuration...';
    await _ensureConfig(targetInterface);

    yield 'Creating the vnStat database...';
    final init = await _shell(
      '${_q('${_binDir.path}/vnstatd')} --config ${_q(_configFile.path)} --initdb',
    );
    if (init.exitCode != 0) {
      throw DependencyException(
        'Database creation failed:\n${_tail(init.stderr)}',
      );
    }

    yield 'Enabling the background service...';
    await _ensureUserService();
    await _shell('systemctl --user daemon-reload');
    final enable = await _shell('systemctl --user enable --now vnstat.service');
    if (enable.exitCode != 0) {
      yield 'Warning: the service could not be started yet '
          '(${_tail(enable.stderr)})';
    }

    final status = await check();
    if (!status.installed) {
      throw const DependencyException(
        'Installation finished but vnStat is still unavailable.',
      );
    }
    yield 'vnStat ready: ${status.version}';
  }

  Future<void> _ensureConfig(String targetInterface) async {
    Directory(_configFile.parent.path).createSync(recursive: true);
    if (_configFile.existsSync()) return;
    await _configFile.writeAsString('''
; vnStat configuration created by WiFi Usage
DatabaseDir "$_home/.local/share/vnstat"
Interface "$targetInterface"
UseLogging 0
CreateDirs 1
UpdateInterval 20
PollInterval 5
SaveInterval 1
MonthRotate 1

''');
  }

  Future<void> _ensureUserService() async {
    final file = File('$_home/.config/systemd/user/vnstat.service');
    await file.parent.create(recursive: true);
    if (file.existsSync()) return;
    await file.writeAsString('''
[Unit]
Description=vnStat network traffic monitor (user level, no root)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart="${_binDir.path}/vnstatd" --nodaemon --config "${_configFile.path}"
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
''');
  }

  Future<String?> _distroId() async {
    try {
      final content = await File('/etc/os-release').readAsString();
      for (final line in content.split('\n')) {
        if (line.startsWith('ID=')) {
          return line.substring(3).replaceAll('"', '').trim();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<bool> _hasCommand(String command) async {
    try {
      final result = await Process.run('sh', ['-c', 'command -v $command']);
      return result.exitCode == 0;
    } on ProcessException {
      return false;
    }
  }

  Future<ProcessResult> _shell(String command, {String? workDir}) {
    return Process.run(
      '/bin/sh',
      ['-c', command],
      workingDirectory: workDir,
      environment: {...Platform.environment, 'HOME': _home},
    );
  }

  File? _findFile(
      Directory dir, {
        required String prefix,
        required String suffix,
      }) {
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (name.startsWith(prefix) && name.endsWith(suffix)) return entity;
    }
    return null;
  }

  String _tail(Object? text) {
    final lines = '$text'.trim().split('\n');
    if (lines.isEmpty || lines.every((l) => l.isEmpty)) return '(no output)';
    return lines.length <= 6
        ? lines.join('\n')
        : '... ${lines.sublist(lines.length - 6).join('\n')}';
  }

  static String _q(String value) => "'${value.replaceAll("'", r"'\''")}'";
}