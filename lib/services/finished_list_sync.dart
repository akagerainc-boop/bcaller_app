import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../core/app_config.dart';
import '../data/api_client.dart';
import '../data/local_database.dart';
import '../domain/bcall_models.dart';
import 'bcall_services.dart';

class FinishedListSync {
  FinishedListSync({
    required ApiClient api,
    required IdentityDatabase database,
    this.onProgress,
    this.onCompleted,
  })  : _api = api,
        _database = database;

  final ApiClient _api;
  final IdentityDatabase _database;
  final void Function(double progress)? onProgress;
  final Future<void> Function()? onCompleted;

  Future<void> sync() async {
    final manifestResponse = await _api.dio.get<Map<String, dynamic>>(
      _api.path('finished-list/manifest'),
    );
    final manifest = manifestResponse.data;
    if (manifest == null) {
      throw const FormatException('The sync manifest was empty.');
    }

    var version = await _database.getSyncVersion();
    final minimumDeltaVersion =
        (manifest['minDeltaVersion'] as num?)?.toInt() ?? 0;
    if (version == 0 || version < minimumDeltaVersion) {
      await _downloadSnapshot(manifest);
      version = await _database.getSyncVersion();
    }

    while (version < ((manifest['latestVersion'] as num?)?.toInt() ?? version)) {
      final response = await _api.dio.get<Map<String, dynamic>>(
        _api.path('finished-list/delta'),
        queryParameters: {'since': version, 'limit': 5000},
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('The sync delta was empty.');
      }
      final fromVersion = (data['fromVersion'] as num?)?.toInt();
      final toVersion = (data['toVersion'] as num?)?.toInt();
      if (fromVersion != version || toVersion == null || toVersion < version) {
        throw const FormatException('The sync delta version is inconsistent.');
      }
      final rawUpserts = data['upserts'];
      final rawDeletes = data['deletes'];
      if (rawUpserts is! List || rawDeletes is! List) {
        throw const FormatException('The sync delta has invalid records.');
      }
      final upserts = rawUpserts
          .whereType<Map<String, dynamic>>()
          .map(CallerIdentity.fromJson)
          .toList(growable: false);
      final deletes = rawDeletes.whereType<String>().toList(growable: false);
      await _database.applyDelta(
        fromVersion: version,
        toVersion: toVersion,
        upserts: upserts,
        deletes: deletes,
      );
      version = toVersion;
      onProgress?.call(
        ((version /
                    ((manifest['latestVersion'] as num?)?.toInt() ?? version))
                .clamp(0, 1))
            .toDouble(),
      );
      if (data['hasMore'] != true) break;
    }
    await onCompleted?.call();
  }

  Future<void> _downloadSnapshot(Map<String, dynamic> manifest) async {
    final snapshot = manifest['snapshot'];
    if (snapshot is! Map<String, dynamic>) {
      throw const FormatException('The sync snapshot is missing.');
    }
    final url = snapshot['url'] as String?;
    final expectedHash = snapshot['sha256'] as String?;
    final version = (snapshot['version'] as num?)?.toInt();
    if (url == null || expectedHash == null || version == null) {
      throw const FormatException('The sync snapshot metadata is incomplete.');
    }

    final tempDirectory = Directory.systemTemp;
    final partialFile = File('${tempDirectory.path}${Platform.pathSeparator}bcall-finished-list.snapshot.part');
    final existingBytes = await partialFile.exists() ? await partialFile.length() : 0;
    final uri = Uri.parse(url);
    final response = await _api.dio.get<ResponseBody>(
      uri.hasScheme ? url : _api.dio.options.baseUrl + url.replaceFirst(RegExp(r'^/'), ''),
      options: Options(
        responseType: ResponseType.stream,
        headers: existingBytes > 0 ? {'Range': 'bytes=$existingBytes-'} : null,
        followRedirects: true,
      ),
    );
    final body = response.data;
    if (body == null) {
      throw const FormatException('The snapshot download was empty.');
    }
    final canAppend = existingBytes > 0 && response.statusCode == 206;
    final sink = partialFile.openWrite(
      mode: canAppend ? FileMode.append : FileMode.write,
    );
    try {
      await for (final bytes in body.stream) {
        sink.add(bytes);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    final actualHash = await sha256.bind(partialFile.openRead()).first;
    if (actualHash.toString().toLowerCase() != expectedHash.toLowerCase()) {
      await partialFile.delete();
      throw const FormatException('The downloaded snapshot failed integrity verification.');
    }

    await _database.beginSnapshotImport();
    final stream = partialFile
        .openRead()
        .transform(gzip.decoder)
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    final chunk = <CallerIdentity>[];
    var imported = 0;
    await for (final line in stream) {
      if (line.trim().isEmpty) continue;
      final decoded = jsonDecode(line);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('A snapshot record is invalid.');
      }
      chunk.add(CallerIdentity.fromJson(decoded));
      if (chunk.length == 5000) {
        await _database.stageSnapshotPage(chunk, version);
        imported += chunk.length;
        chunk.clear();
        final count = (snapshot['recordCount'] as num?)?.toInt();
        if (count != null && count > 0) {
          onProgress?.call((imported / count).clamp(0, 1).toDouble());
        }
      }
    }
    if (chunk.isNotEmpty) {
      await _database.stageSnapshotPage(chunk, version);
      imported += chunk.length;
    }
    final expectedRecords = (snapshot['recordCount'] as num?)?.toInt();
    if (expectedRecords != null && expectedRecords != imported) {
      throw const FormatException('The snapshot record count did not match.');
    }
    await _database.commitSnapshot(version);
    await partialFile.delete();
    onProgress?.call(1);
  }
}

class FinishedListSyncScheduler {
  FinishedListSyncScheduler(this._sync);

  final FinishedListSync _sync;

  Future<void> initialize({bool wifiOnly = false}) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    await Workmanager().initialize(bcallBackgroundDispatcher);
    await configure(wifiOnly: wifiOnly);
  }

  static Future<void> configure({required bool wifiOnly}) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    await Workmanager().cancelByUniqueName('bcall-finished-list-sync');
    await Workmanager().cancelByUniqueName('bcall-finished-list-sync-startup');
    await Workmanager().cancelByUniqueName('bcall-pending-number-sync');
    await Workmanager().registerPeriodicTask(
      'bcall-finished-list-sync',
      'finished-list-sync',
      frequency: const Duration(hours: 1),
      constraints: Constraints(
        networkType: Platform.isAndroid && wifiOnly
            ? NetworkType.unmetered
            : NetworkType.connected,
        requiresBatteryNotLow: true,
      ),
    );
    if (Platform.isAndroid) {
      await Workmanager().registerPeriodicTask(
        'bcall-pending-number-sync',
        'pending-number-sync',
        frequency: const Duration(minutes: 15),
        constraints: Constraints(
          networkType: wifiOnly ? NetworkType.unmetered : NetworkType.connected,
          requiresBatteryNotLow: true,
        ),
      );
    }
    await Workmanager().registerOneOffTask(
      'bcall-finished-list-sync-startup',
      'finished-list-sync',
      constraints: Constraints(
        networkType: Platform.isAndroid && wifiOnly
            ? NetworkType.unmetered
            : NetworkType.connected,
      ),
      existingWorkPolicy: ExistingWorkPolicy.keep,
    );
  }

  static Future<void> cancel() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    await Workmanager().cancelByUniqueName('bcall-finished-list-sync');
    await Workmanager().cancelByUniqueName('bcall-finished-list-sync-startup');
    await Workmanager().cancelByUniqueName('bcall-pending-number-sync');
  }

  Future<void> runNow() => _sync.sync();

  static const maxAge = AppConfig.outboxMaxAge;
}

@pragma('vm:entry-point')
void bcallBackgroundDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    final services = BCallServices.fromConfig();
    if (services.isMock || services.apiClient == null) return true;
    try {
      await services.prepareLocalStorage();
      await services.notifications.initialize();
      if (taskName == 'pending-number-sync') {
        await services.processPendingNumbers();
        return true;
      }
      await FinishedListSync(
        api: services.apiClient!,
        database: services.identityDatabase,
        onCompleted: Platform.isIOS
            ? services.protection.reloadIosDirectory
            : null,
      ).sync();
      await services.processPendingNumbers();
      return true;
    } on DioException catch (error, stackTrace) {
      developer.log(
        'Background finished-list sync failed.',
        name: 'bcall.sync',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    } on Object catch (error, stackTrace) {
      developer.log(
        'Background finished-list sync failed.',
        name: 'bcall.sync',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  });
}
