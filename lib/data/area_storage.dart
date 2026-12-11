import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Where downloaded areas live: files on Android and iOS, memory on the web (gone when the tab closes).
abstract class AreaStorage {
  factory AreaStorage.forPlatform() => kIsWeb ? MemoryAreaStorage() : FileAreaStorage();

  bool get isPersistent;

  Future<Uint8List?> read(String path);

  Future<void> write(String path, Uint8List bytes);

  Future<void> deleteFolder(String folder);
}

class FileAreaStorage implements AreaStorage {
  FileAreaStorage({Future<Directory> Function()? rootDirectory})
    : _rootDirectory = rootDirectory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _rootDirectory;
  Directory? _root;

  @override
  bool get isPersistent => true;

  Future<File> _file(String path) async {
    final Directory root = _root ??= await _rootDirectory();
    return File("${root.path}/$path");
  }

  @override
  Future<Uint8List?> read(String path) async {
    final File file = await _file(path);
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> write(String path, Uint8List bytes) async {
    final File file = await _file(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<void> deleteFolder(String folder) async {
    final Directory root = _root ??= await _rootDirectory();
    final directory = Directory("${root.path}/$folder");
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      return;
    }
  }
}

class MemoryAreaStorage implements AreaStorage {
  final Map<String, Uint8List> _files = {};

  @override
  bool get isPersistent => false;

  @override
  Future<Uint8List?> read(String path) async => _files[path];

  @override
  Future<void> write(String path, Uint8List bytes) async => _files[path] = bytes;

  @override
  Future<void> deleteFolder(String folder) async => _files.removeWhere((path, _) => path.startsWith("$folder/"));
}
