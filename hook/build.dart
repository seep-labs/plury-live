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
    ['rustc', '--release', '--crate-type', 'staticlib', '--target', target.rust],
    root.resolve('native/rust/').toFilePath(),
    {
      ...target.environment,
      'CARGO_TARGET_DIR': cargoDir,
      'CARGO_ENCODED_RUSTFLAGS': [
        '--remap-path-prefix=${root.toFilePath()}=',
        '--remap-path-prefix=${Platform.environment['CARGO_HOME'] ?? '${Platform.environment['HOME']}/.cargo'}=/cargo',
      ].join('\x1f'),
    },
  );

  final cmakeDir = '${work.path}cmake';
  final native = root.resolve('native/').toFilePath();
  await _run(
    'cmake',
    [
      '-S', native, '-B', cmakeDir, '-G', 'Ninja', //
      '-DCMAKE_BUILD_TYPE=Release',
      '-DTINYASR_LIBRARY=$cargoDir/${target.rust}/release/libplury_rust.a',
      ...target.cmake,
    ],
    native,
    target.environment,
  );
  await _run('cmake', ['--build', cmakeDir, '--target', 'plury_live_engine'], native, target.environment);

  output.assets.code.add(
    CodeAsset(
      package: input.packageName,
      name: 'engine/bindings.dart',
      linkMode: DynamicLoadingBundled(),
      file: Uri.file('$cmakeDir/${code.targetOS.dylibFileName('plury_live_engine')}'),
    ),
  );
  output.dependencies.addAll([
    for (final folder in ['native/', 'third_party/tinyasr/src/', 'third_party/tinytranslate/src/'])
      for (final file in Directory.fromUri(root.resolve(folder)).listSync(recursive: true))
        if (file is File) file.uri,
    root.resolve('tool/fetch_engine.sh'),
    root.resolve('tool/engine.patch'),
  ]);
});

({String name, String rust, List<String> cmake, Map<String, String> environment}) _target(CodeConfig code) {
  final arch = code.targetArchitecture;
  // CMAKE_OSX_ARCHITECTURES stays unset for Apple systems: Marian does not accept arm64 there, and finds it by itself.
  switch (code.targetOS) {
    case OS.android when arch == Architecture.arm64:
      // <ndk>/toolchains/llvm/prebuilt/<host>/bin/clang
      final compiler = code.cCompiler!.compiler.toFilePath();
      final bin = compiler.substring(0, compiler.lastIndexOf('/'));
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
        environment: {
          'CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER': '$bin/aarch64-linux-android${code.android.targetNdkApi}-clang',
        },
      );
    case OS.iOS when arch == Architecture.arm64:
      final simulator = code.iOS.targetSdk == IOSSdk.iPhoneSimulator;
      final version = _version(code.iOS.deploymentVersion);
      return (
        name: simulator ? 'ios-simulator-arm64' : 'ios-arm64',
        rust: simulator ? 'aarch64-apple-ios-sim' : 'aarch64-apple-ios',
        cmake: [
          '-DCMAKE_SYSTEM_NAME=iOS',
          '-DCMAKE_SYSTEM_PROCESSOR=arm64',
          '-DCMAKE_OSX_SYSROOT=${simulator ? 'iphonesimulator' : 'iphoneos'}',
          '-DCMAKE_OSX_DEPLOYMENT_TARGET=$version',
          '-DCMAKE_MACOSX_BUNDLE=OFF',
        ],
        environment: {..._xcode(code), 'IPHONEOS_DEPLOYMENT_TARGET': version},
      );
    case OS.macOS when arch == Architecture.arm64:
      // For `flutter test` on a Mac.
      final version = _version(code.macOS.deploymentVersion);
      return (
        name: 'macos-arm64',
        rust: 'aarch64-apple-darwin',
        cmake: ['-DCMAKE_OSX_DEPLOYMENT_TARGET=$version'],
        environment: {..._xcode(code), 'MACOSX_DEPLOYMENT_TARGET': version},
      );
    case OS.linux when arch == Architecture.x64:
      return (name: 'linux-x64', rust: 'x86_64-unknown-linux-gnu', cmake: [], environment: {});
    default:
      throw UnsupportedError('Plury Live has no engine build for ${code.targetOS} on $arch yet');
  }
}

String _version(AppleVersion v) => '${v.major}.${v.minor}';

/// Flutter does not pass DEVELOPER_DIR on, so CMake and Cargo would use the Mac's default tools, which may lack iOS.
Map<String, String> _xcode(CodeConfig code) {
  // <Xcode>/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang
  final compiler = code.cCompiler?.compiler.toFilePath() ?? '';
  final end = compiler.indexOf('/Toolchains/');
  return end < 0 ? {} : {'DEVELOPER_DIR': compiler.substring(0, end)};
}

Future<void> _run(String command, List<String> arguments, String folder, [Map<String, String>? environment]) async {
  final result = await Process.run(command, arguments, workingDirectory: folder, environment: environment);
  if (result.exitCode != 0) {
    throw Exception('$command ${arguments.join(' ')} failed:\n${result.stdout}\n${result.stderr}');
  }
}
