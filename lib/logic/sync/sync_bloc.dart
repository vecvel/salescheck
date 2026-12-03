import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:googleapis/drive/v3.dart' as drive;
import '../../data/backup/backup_service.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../core/network/google_drive_service.dart';
import '../../core/network/preference_service.dart';

// Events
abstract class SyncEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class InitializeSync extends SyncEvent {}
class ConnectDrive extends SyncEvent {}
class DisconnectDrive extends SyncEvent {}
class TriggerBackup extends SyncEvent {}
class ListBackups extends SyncEvent {}

/// Downloads and checks a Drive backup, then asks to confirm
/// ([BackupReadyToRestore]).
class RestoreFromBackup extends SyncEvent {
  final String fileId;
  RestoreFromBackup(this.fileId);
  @override
  List<Object?> get props => [fileId];
}

/// The user confirmed: replace everything with [backup].
class ConfirmRestore extends SyncEvent {
  final OpenedBackup backup;
  ConfirmRestore(this.backup);
  @override
  List<Object?> get props => [backup];
}

/// The user kept their data: forget [backup].
class CancelRestore extends SyncEvent {
  final OpenedBackup backup;
  CancelRestore(this.backup);
  @override
  List<Object?> get props => [backup];
}

class UpdateAutoSyncInterval extends SyncEvent {
  final String interval;
  UpdateAutoSyncInterval(this.interval);
  @override
  List<Object?> get props => [interval];
}

// States
abstract class SyncState extends Equatable {
  @override
  List<Object?> get props => [];
}

class SyncInitial extends SyncState {}

class SyncInProgress extends SyncState {
  final String message;
  SyncInProgress(this.message);
  @override
  List<Object?> get props => [message];
}

class SyncSuccess extends SyncState {
  final String message;
  final String? userEmail;

  /// Set after a restore: screens reload what they hold.
  final bool restored;
  SyncSuccess(this.message, {this.userEmail, this.restored = false});
  @override
  List<Object?> get props => [message, userEmail, restored];
}

class SyncError extends SyncState {
  final String message;
  SyncError(this.message);
  @override
  List<Object?> get props => [message];
}

/// A Drive backup was read and checked; the screen asks before restoring.
class BackupReadyToRestore extends SyncState {
  final OpenedBackup backup;
  BackupReadyToRestore(this.backup);
  @override
  List<Object?> get props => [backup];
}

class BackupsListLoaded extends SyncState {
  final List<drive.File> backups;
  BackupsListLoaded(this.backups);
  @override
  List<Object?> get props => [backups];
}

class SyncBloc extends Bloc<SyncEvent, SyncState> {
  final BackupService backups;
  final PreferenceService preferenceService;

  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  GoogleDriveService? _driveService;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _authSubscription;
  GoogleSignInAccount? _currentUser;

  bool get isConnected => _currentUser != null && _driveService != null;
  String? get userEmail => _currentUser?.email;

  SyncBloc({required this.backups, required this.preferenceService}) : super(SyncInitial()) {
    on<InitializeSync>(_onInitializeSync);
    on<ConnectDrive>(_onConnectDrive);
    on<DisconnectDrive>(_onDisconnectDrive);
    on<TriggerBackup>(_onTriggerBackup);
    on<ListBackups>(_onListBackups);
    on<RestoreFromBackup>(_onRestoreFromBackup);
    on<ConfirmRestore>(_onConfirmRestore);
    on<CancelRestore>((event, emit) async {
      await event.backup.discard();
      emit(SyncInitial());
    });
    on<UpdateAutoSyncInterval>(_onUpdateAutoSyncInterval);

    _initSignIn();
  }

  void _initSignIn() async {
    try {
      await _googleSignIn.initialize();
      _authSubscription = _googleSignIn.authenticationEvents.listen(
        _handleAuthenticationEvent,
        onError: _handleAuthenticationError,
      );
      if (kDebugMode) print('SyncBloc: Attempting lightweight authentication...');
      await _googleSignIn.attemptLightweightAuthentication();
    } catch (error) {
      if (kDebugMode) print('SyncBloc: Silent sign-in notice: $error');
    }
  }

  void _handleAuthenticationEvent(GoogleSignInAuthenticationEvent event) {
    if (event is GoogleSignInAuthenticationEventSignIn) {
      _currentUser = event.user;
      if (kDebugMode) print('SyncBloc: User signed in via event: ${_currentUser?.email}');
      add(InitializeSync());
    } else if (event is GoogleSignInAuthenticationEventSignOut) {
      _currentUser = null;
      _driveService = null;
      if (kDebugMode) print('SyncBloc: User signed out via event');
    }
  }

  void _handleAuthenticationError(Object error) {
    if (kDebugMode) print('SyncBloc: Authentication error: $error');
  }

  @override
  Future<void> close() {
    _authSubscription?.cancel();
    return super.close();
  }

  String _mapErrorToMessage(dynamic error) {
    if (error is GoogleSignInException) {
      switch (error.code) {
        case GoogleSignInExceptionCode.canceled:
          return 'Sign-in was cancelled.';
        default:
          return 'Google sign-in failed: ${error.description ?? 'Unknown error'}';
      }
    }

    if (error is UnsupportedBackupFormatException) {
      return 'This backup was made by a newer version of the app. Please update the app to restore it.';
    }
    if (error is FormatException || error is TypeError) {
      return 'This file is not a valid Salescheck backup.';
    }

    final errorStr = error.toString().toLowerCase();
    if (errorStr.contains('drive.googleapis.com') || (errorStr.contains('403') && errorStr.contains('drive'))) {
      return 'Google Drive API is not enabled for this project. Please enable it in Google Cloud Console.';
    }
    if (errorStr.contains('network') || errorStr.contains('socketexception')) {
      return 'Internet connection error.';
    }
    return 'Something went wrong while syncing.';
  }

  Future<void> _onInitializeSync(InitializeSync event, Emitter<SyncState> emit) async {
    if (_currentUser == null) return;
    
    try {
      final authClient = _currentUser!.authorizationClient;
      final List<String> driveScopes = [drive.DriveApi.driveFileScope];
      
      GoogleSignInClientAuthorization? authorization =
          await authClient.authorizationForScopes(driveScopes);

      // If we have authorization, initialize drive service silently
      if (authorization != null) {
        final headers = {'Authorization': 'Bearer ${authorization.accessToken}'};
        final client = GoogleHttpClient(headers);
        final driveApi = drive.DriveApi(client);
        _driveService = GoogleDriveService(driveApi);
        emit(SyncSuccess('Connected as ${_currentUser!.email}', userEmail: _currentUser!.email));
        
        // Check for auto-sync
        await _checkAutoSync();
      }
    } catch (e) {
      if (kDebugMode) print('SyncBloc: Silent initialization failed: $e');
    }
  }

  Future<void> _checkAutoSync() async {
    final interval = preferenceService.getAutoSyncInterval();
    if (interval == 'off') return;

    final lastSync = preferenceService.getLastSyncTime();
    final now = DateTime.now();

    bool shouldSync = false;
    if (lastSync == null) {
      shouldSync = true;
    } else {
      switch (interval) {
        case 'daily':
          shouldSync = now.difference(lastSync).inDays >= 1;
          break;
        case 'weekly':
          shouldSync = now.difference(lastSync).inDays >= 7;
          break;
        case 'monthly':
          shouldSync = now.difference(lastSync).inDays >= 30;
          break;
      }
    }

    if (shouldSync && _driveService != null) {
      try {
        await _uploadBackup();
        await preferenceService.setLastSyncTime(now);
        if (kDebugMode) print('SyncBloc: Auto-sync completed');
      } catch (e) {
        if (kDebugMode) print('SyncBloc: Auto-sync paused: ${_mapErrorToMessage(e)}');
      }
    }
  }

  Future<void> _onConnectDrive(ConnectDrive event, Emitter<SyncState> emit) async {
    emit(SyncInProgress('Connecting to Google Drive...'));
    try {
      GoogleSignInAccount? account = _currentUser;

      if (account == null) {
        if (_googleSignIn.supportsAuthenticate()) {
          account = await _googleSignIn.authenticate(
            scopeHint: [drive.DriveApi.driveFileScope, 'email'],
          );
        } else {
          throw 'This platform does not support interactive sign-in.';
        }
      }

      _currentUser = account;
      final authClient = account.authorizationClient;
      final List<String> driveScopes = [drive.DriveApi.driveFileScope];

      GoogleSignInClientAuthorization? authorization =
          await authClient.authorizationForScopes(driveScopes);

      authorization ??= await authClient.authorizeScopes(driveScopes);

      final headers = {'Authorization': 'Bearer ${authorization.accessToken}'};
      final client = GoogleHttpClient(headers);
      final driveApi = drive.DriveApi(client);
      _driveService = GoogleDriveService(driveApi);

      // Authenticate with Firebase Auth using Google Credentials
      try {
        final credential = fb_auth.GoogleAuthProvider.credential(
          accessToken: authorization.accessToken,
        );
        await fb_auth.FirebaseAuth.instance.signInWithCredential(credential);
        if (kDebugMode) print('SyncBloc: Successfully authenticated with Firebase Auth!');
      } catch (fbErr) {
        if (kDebugMode) print('SyncBloc: Firebase Auth sign-in notice: $fbErr');
      }

      emit(SyncSuccess('Connected as ${account.email}', userEmail: account.email));
    } catch (e) {
      emit(SyncError(_mapErrorToMessage(e)));
    }
  }

  Future<void> _onDisconnectDrive(DisconnectDrive event, Emitter<SyncState> emit) async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    _currentUser = null;
    _driveService = null;
    emit(SyncInitial());
  }

  Future<void> _onTriggerBackup(TriggerBackup event, Emitter<SyncState> emit) async {
    if (_driveService == null) {
      emit(SyncError('Drive not connected.'));
      return;
    }
    emit(SyncInProgress('Backing up data...'));
    try {
      await _uploadBackup();
      final now = DateTime.now();
      await preferenceService.setLastSyncTime(now);
      emit(SyncSuccess('Backup completed successfully!', userEmail: _currentUser?.email));
    } catch (e) {
      emit(SyncError(_mapErrorToMessage(e)));
    }
  }

  Future<void> _onListBackups(ListBackups event, Emitter<SyncState> emit) async {
    if (_driveService == null) {
      emit(SyncError('Drive not connected.'));
      return;
    }
    emit(SyncInProgress('Fetching backups...'));
    try {
      final backups = await _driveService!.listBackups();
      emit(BackupsListLoaded(backups));
    } catch (e) {
      emit(SyncError(_mapErrorToMessage(e)));
    }
  }

  Future<void> _onRestoreFromBackup(RestoreFromBackup event, Emitter<SyncState> emit) async {
    if (_driveService == null) {
      emit(SyncError('Drive not connected.'));
      return;
    }
    emit(SyncInProgress('Downloading backup...'));
    final dir = await Directory.systemTemp.createTemp('salescheck-drive-');
    try {
      final file = await _driveService!.downloadBackup(
        event.fileId,
        File('${dir.path}/backup'),
      );
      emit(BackupReadyToRestore(await backups.open(file)));
    } catch (e) {
      emit(SyncError(_mapErrorToMessage(e)));
    } finally {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _onConfirmRestore(ConfirmRestore event, Emitter<SyncState> emit) async {
    emit(SyncInProgress('Restoring data...'));
    try {
      await backups.restore(event.backup);
      emit(SyncSuccess(
        'Data restored successfully!',
        userEmail: _currentUser?.email,
        restored: true,
      ));
    } catch (e) {
      emit(SyncError(_mapErrorToMessage(e)));
    }
  }

  /// Makes a full backup file and puts it in Drive.
  Future<void> _uploadBackup() async {
    final file = await backups.create();
    try {
      await _driveService!.uploadBackupFile(file);
    } finally {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  Future<void> _onUpdateAutoSyncInterval(UpdateAutoSyncInterval event, Emitter<SyncState> emit) async {
    await preferenceService.setAutoSyncInterval(event.interval);
    emit(SyncSuccess('Auto-sync set to ${event.interval}', userEmail: _currentUser?.email));
  }
}
