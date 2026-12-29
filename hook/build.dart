// SPDX-License-Identifier: GPL-3.0-or-later
//
// Builds the native engine (TinyASR with Cargo, Bergamot with CMake) for the platform Flutter is building for, and
// bundles it with the app. Flutter runs this by itself.
import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

void main(List<String> args) => build(args, (input, output) async {
  if (!input.config.buildCodeAssets) return;
  final code = input.config.code;
  final target = _target(code);
  final root = input.packageRoot;
  final work = Directory.fromUri(input.outputDirectoryShared.resolve('${target.name}/'))..createSync(recursive: true);

  final cargoDir = '${work.path}cargo';
  await _run(
    'cargo',
    ['rustc', '--release', '--features', 'c-api', '--crate-type', 'staticlib', '--target', target.rust],
    root.resolve('third_party/tinyasr/').toFilePath(),
    {
      'CARGO_TARGET_DIR': cargoDir,
      'CARGO_ENCODED_RUSTFLAGS': [
        '--remap-path-prefix=${root.toFilePath()}=',
        '--remap-path-prefix=${Platform.environment['CARGO_HOME'] ?? '${Platform.environment['HOME']}/.cargo'}=/cargo',
      ].join('\x1f'),
    },
  );

  final cmakeDir = '${work.path}cmake';
  final native = root.resolve('native/').toFilePath();
  await _run('cmake', [
    '-S', native, '-B', cmakeDir, '-G', 'Ninja', //
    '-DCMAKE_BUILD_TYPE=Release',
    '-DTINYASR_LIBRARY=$cargoDir/${target.rust}/release/libtinyasr.a',
    ...target.cmake,
  ], native);
  await _run('cmake', ['--build', cmakeDir, '--target', 'plury_live_engine'], native);

  output.assets.code.add(
    CodeAsset(
      package: input.packageName,
      name: 'engine/bindings.dart',
      linkMode: DynamicLoadingBundled(),
      file: Uri.file('$cmakeDir/${code.targetOS.dylibFileName('plury_live_engine')}'),
    ),
  );
  output.dependencies.addAll([
    for (final folder in ['native/', 'third_party/tinyasr/src/'])
      for (final file in Directory.fromUri(root.resolve(folder)).listSync(recursive: true))
        if (file is File) file.uri,
    root.resolve('tool/fetch_engine.sh'),
  ]);
});

({String name, String rust, List<String> cmake}) _target(CodeConfig code) {
  final arch = code.targetArchitecture;
  switch (code.targetOS) {
    case OS.android when arch == Architecture.arm64:
      // <ndk>/toolchains/llvm/prebuilt/<host>/bin/clang
      final compiler = code.cCompiler!.compiler.toFilePath();
      final ndk = compiler.substring(0, compiler.indexOf('/toolchains/llvm/'));
      return (
        name: 'android-arm64',
        rust: 'aarch64-linux-android',
        cmake: [
          '-DCMAKE_TOOLCHAIN_FILE=$ndk/build/cmake/android.toolchain.cmake',
          '-DANDROID_ABI=arm64-v8a',
          '-DANDROID_PLATFORM=android-${code.android.targetNdkApi}',
          '-DANDROID_STL=c++_static',
        ],
      );
    case OS.linux when arch == Architecture.x64:
      return (name: 'linux-x64', rust: 'x86_64-unknown-linux-gnu', cmake: []);
    default:
      // iPhone comes after Android; see docs/plan.md.
      throw UnsupportedError('Plury Live has no engine build for ${code.targetOS} on $arch yet');
  }
}

Future<void> _run(String command, List<String> arguments, String folder, [Map<String, String>? environment]) async {
  final result = await Process.run(command, arguments, workingDirectory: folder, environment: environment);
  if (result.exitCode != 0) {
    throw Exception('$command ${arguments.join(' ')} failed:\n${result.stdout}\n${result.stderr}');
  }
}
