// Manual end-to-end check for DependencyService.install().
//
// Usage:
//   HOME=<empty-test-home> PATH=<stub-systemctl>:$PATH \
//     dart run tool/check_install.dart <test-home>
//
// Everything except `systemctl` runs for real: dnf download, rpm extraction,
// binary copy, config/database creation. `systemctl` is a logging stub so no
// real user service is modified.
import 'dart:io';

import 'package:wifi_usage/services/dependency_service.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('usage: dart run tool/check_install.dart <home>');
    exit(2);
  }
  final home = args[0];
  final service = DependencyService(home: home);

  final status = await service.check();
  stdout.writeln('before: installed=${status.installed}');

  await for (final line in service.install()) {
    stdout.writeln('[install] $line');
  }

  final binary = File('$home/.local/bin/vnstat');
  final config = File('$home/.config/vnstat/vnstat.conf');
  final unit = File('$home/.config/systemd/user/vnstat.service');
  stdout.writeln('binary:  ${binary.existsSync()} (${binary.path})');
  stdout.writeln('config:  ${config.existsSync()} (${config.path})');
  stdout.writeln('service: ${unit.existsSync()} (${unit.path})');

  final after = await service.check();
  stdout.writeln('after: installed=${after.installed} ${after.version ?? ''}');
  if (!binary.existsSync() || !after.installed) {
    exitCode = 1;
  }
}
