import 'dart:developer' as developer;
import 'dart:io';

import 'package:dio/dio.dart';

import '../core/app_config.dart';
import '../data/bcall_backend.dart';
import '../data/local_database.dart';
import '../domain/bcall_models.dart';
import 'platform_protection.dart';

class PendingNumberSync {
  const PendingNumberSync({
    required this.backend,
    required this.database,
    required this.notifications,
  });

  final BCallBackend backend;
  final IdentityDatabase database;
  final BCallNotificationService notifications;

  Future<void> process() async {
    final autoUploadConsent =
        await database.getLocalSetting('upload_unknown_numbers') == 'true';
    final entries = await database.pendingNumbers();
    final tickets = <_Ticket>[];
    for (final entry in entries) {
      if (entry.requiresConsent && !autoUploadConsent) continue;
      if (entry.state == 'uploaded') {
        final ticketId = entry.ticketId;
        final uploadedAt = entry.uploadedAt;
        if (ticketId != null && uploadedAt != null) {
          tickets.add(
            _Ticket(entry, ticketId, uploadedAt, _isStale(entry.createdAt)),
          );
        }
        continue;
      }

      try {
        final result = await backend.enqueuePendingNumber(
          entry.phone,
          entry.createdAt,
          emergency: entry.emergency,
        );
        if (result.status == LookupStatus.identified) {
          final identity = result.identity;
          if (identity == null) {
            throw const FormatException(
              'The pending lookup identified a caller without identity data.',
            );
          }
          await _completeIdentified(entry, result);
          await _showEntry(
            entry,
            title: formatCallerLabel(
              identity,
              Platform.isIOS
                  ? CallerLabelPlatform.ios
                  : CallerLabelPlatform.android,
            ),
            body: '${formatCallerSubtitle(identity)} · ${entry.phone}',
          );
          continue;
        }
        if (result.status == LookupStatus.notFound) {
          await _completeUnknown(entry);
          await _showEntry(
            entry,
            title: 'Unidentified number',
            body: entry.phone,
          );
          continue;
        }
        final ticketId = result.ticketId;
        if (ticketId == null || ticketId.isEmpty) {
          await database.updatePendingNumber(entry.id, state: 'failed');
          await database.updateCallsForNumber(entry.phone, 'unidentified');
          _log('A pending-number response did not include a ticket id.');
          await _showEntry(
            entry,
            title: 'Unidentified number',
            body: entry.phone,
          );
          continue;
        }
        final uploadedAt = DateTime.now().toUtc();
        await database.updatePendingNumber(
          entry.id,
          ticketId: ticketId,
          uploadedAt: uploadedAt,
          state: 'uploaded',
        );
        final ticket = _Ticket(
          entry,
          ticketId,
          uploadedAt,
          _isStale(entry.createdAt),
          retryAfterSec: result.retryAfterSec,
        );
        tickets.add(ticket);
        await _show(ticket, title: 'Identifying caller…', body: entry.phone);
      } on DioException catch (error, stackTrace) {
        _log('Pending-number upload failed.', error, stackTrace);
      } on BackendException catch (error, stackTrace) {
        _log('Pending-number upload failed.', error, stackTrace);
      } catch (error, stackTrace) {
        _log('Pending-number upload failed.', error, stackTrace);
      }
    }

    for (var index = 0; index < tickets.length; index += 5) {
      final end = (index + 5).clamp(0, tickets.length);
      await Future.wait(tickets.sublist(index, end).map(_poll));
    }
  }

  Future<void> _poll(_Ticket ticket) async {
    final elapsedAtUpload = DateTime.now().toUtc().difference(
      ticket.uploadedAt,
    );
    final remaining = AppConfig.identificationWindow - elapsedAtUpload;
    if (remaining <= Duration.zero) {
      await _completeUnknown(ticket.entry);
      await _show(
        ticket,
        title: 'Unidentified number',
        body: ticket.entry.phone,
      );
      return;
    }

    final stopwatch = Stopwatch()..start();
    var delaySeconds =
        ticket.retryAfterSec ?? AppConfig.pollingInterval.inSeconds;
    var retrySeconds = 1;
    while (stopwatch.elapsed < remaining) {
      final wait = Duration(seconds: delaySeconds.clamp(1, 25).toInt());
      final timeLeft = remaining - stopwatch.elapsed;
      await Future<void>.delayed(wait > timeLeft ? timeLeft : wait);
      if (stopwatch.elapsed >= remaining) break;

      try {
        final result = await backend.pollPendingNumber(ticket.ticketId);
        retrySeconds = 1;
        if (result.status == LookupStatus.identified) {
          final identity = result.identity;
          if (identity == null) {
            throw const FormatException(
              'The pending lookup identified a caller without identity data.',
            );
          }
          await _completeIdentified(ticket.entry, result);
          await _show(
            ticket,
            title: formatCallerLabel(
              identity,
              Platform.isIOS
                  ? CallerLabelPlatform.ios
                  : CallerLabelPlatform.android,
            ),
            body: '${formatCallerSubtitle(identity)} · ${ticket.entry.phone}',
          );
          return;
        }
        if (result.status == LookupStatus.notFound) {
          await _completeUnknown(ticket.entry);
          await _show(
            ticket,
            title: 'Unidentified number',
            body: ticket.entry.phone,
          );
          return;
        }
        delaySeconds =
            result.retryAfterSec ?? AppConfig.pollingInterval.inSeconds;
      } on DioException catch (error, stackTrace) {
        _log('Pending-number poll failed; retrying.', error, stackTrace);
        delaySeconds = retrySeconds;
        retrySeconds = (retrySeconds * 2).clamp(1, 30).toInt();
      } on BackendException catch (error, stackTrace) {
        _log('Pending-number poll failed; retrying.', error, stackTrace);
        delaySeconds = retrySeconds;
        retrySeconds = (retrySeconds * 2).clamp(1, 30).toInt();
      }
    }

    await _completeUnknown(ticket.entry);
    await _show(ticket, title: 'Unidentified number', body: ticket.entry.phone);
  }

  Future<void> _completeIdentified(
    PendingOutboxEntry entry,
    LookupResult result,
  ) async {
    final identity = result.identity;
    if (identity == null || identity.phone != entry.phone) {
      throw const FormatException(
        'The pending lookup returned an invalid caller identity.',
      );
    }
    await database.putIdentity(identity);
    await database.updatePendingNumber(entry.id, state: 'identified');
    await database.updateCallsForNumber(entry.phone, 'identified');
  }

  Future<void> _completeUnknown(PendingOutboxEntry entry) async {
    await database.updatePendingNumber(entry.id, state: 'not_found');
    await database.updateCallsForNumber(entry.phone, 'unidentified');
  }

  Future<void> _show(
    _Ticket ticket, {
    required String title,
    required String body,
  }) => _showEntry(ticket.entry, title: title, body: body, stale: ticket.stale);

  Future<void> _showEntry(
    PendingOutboxEntry entry, {
    required String title,
    required String body,
    bool? stale,
  }) async {
    final id = entry.notificationId;
    if (!(stale ?? _isStale(entry.createdAt)) && id != null) {
      final showCallerNames =
          await database.getLocalSetting('show_caller_names_on_lock_screen') ==
          'true';
      await notifications.showCallerUpdate(
        id: id,
        title: showCallerNames ? title : 'BCall caller update',
        body: showCallerNames ? body : 'Open BCall to view this update.',
        payload: entry.phone,
      );
    }
  }

  bool _isStale(DateTime createdAt) =>
      DateTime.now().toUtc().difference(createdAt.toUtc()) >
      AppConfig.outboxMaxAge;

  void _log(String message, [Object? error, StackTrace? stackTrace]) {
    developer.log(
      message,
      name: 'bcall.pending',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

class _Ticket {
  const _Ticket(
    this.entry,
    this.ticketId,
    this.uploadedAt,
    this.stale, {
    this.retryAfterSec,
  });

  final PendingOutboxEntry entry;
  final String ticketId;
  final DateTime uploadedAt;
  final bool stale;
  final int? retryAfterSec;
}
