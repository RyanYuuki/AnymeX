import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/watchium/watchium_models.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';

class WatchiumService extends GetxController {
  static const _joinTimeout = Duration(seconds: 10);

  io.Socket? _socket;
  String? _token;
  String? _userId;
  String? _currentRoomCode;
  bool _isHost = false;
  Timer? _heartbeatTimer;
  Timer? _pingTimer;
  Worker? _paneUnreadWorker;
  String? _lastClientId;

  Completer<bool>? _joinCompleter;

  String? _pendingPassword;

  String? _roomPassword;

  final Rx<WatchiumRoomState?> roomState = Rx(null);
  final RxList<WatchiumChatMessage> chatMessages = RxList();
  final RxList<WatchiumReaction> reactions = RxList();
  final RxBool isConnected = false.obs;
  final RxBool isConnecting = false.obs;
  final RxBool isReconnecting = false.obs;
  final RxString error = ''.obs;
  final RxBool isHost = false.obs;
  final RxString roomCode = ''.obs;
  final RxBool hasPassword = false.obs;
  final RxInt rttMs = 0.obs;
  final RxInt unreadChatCount = 0.obs;
  final RxBool isReady = false.obs;

  String get serverUrl =>
      dotenv.env['WATCHIUM_SERVER_URL'] ??
      WatchiumKeys.serverUrl.get<String>('');

  String get _apiToken => dotenv.env['WATCHIUM_API_TOKEN'] ?? '';

  final RxBool inRoom = false.obs;

  final RxBool isJoining = false.obs;

  final RxBool isPartyPaneOpened = false.obs;

  String? get currentUserId => _userId;

  bool get isCohost {
    if (_userId == null) return false;
    final me = roomState.value?.members
        .where((m) => m.userId == _userId && m.role == 'cohost');
    return me != null && me.isNotEmpty;
  }

  bool get canModerateChat => isHost.value || isCohost;

  bool get canControlPlayback {
    if (_currentRoomCode == null) return false;
    if (_isHost) return true;
    final state = roomState.value;
    if (state == null) return false;
    return !state.onlyHostControls;
  }

  @override
  void onInit() {
    super.onInit();
    _paneUnreadWorker = ever(isPartyPaneOpened, (opened) {
      if (opened) unreadChatCount.value = 0;
    });
  }

  final RxBool followHost = (WatchiumKeys.followHost.get<bool>(true)).obs;

  void setFollowHost(bool value) {
    followHost.value = value;
    WatchiumKeys.followHost.set(value);
  }

  static Future<bool> confirmAndLeave(BuildContext context) async {
    try {
      final watchium = Get.find<WatchiumService>();
      if (watchium.inRoom.value) {
        final result = await showDialog<bool>(
          context: context,
          builder: (ctx) => AnymeXDialog(
            title: ctx.l10n.leaveWatchTogether,
            message: ctx.l10n.youWillLeaveTheRoom,
            cancelText: ctx.l10n.actionCancel,
            confirmText: ctx.l10n.leave,
            cancelResultGetter: () => false,
            confirmResultGetter: () => true,
            onConfirm: () {},
          ),
        );
        if (result == true) {
          watchium.leaveRoom();
          return true;
        }
        return false;
      }
    } catch (_) {}
    return true;
  }

  bool get canSendChat {
    final state = roomState.value;
    if (state == null) return false;
    if (state.chatDisabled) return false;
    if (state.announcementMode && !isHost.value && !isCohost) return false;
    return true;
  }

  void _updateInRoom() {
    inRoom.value = _currentRoomCode != null && _socket?.connected == true;
  }

  Future<bool> login() async {
    try {
      final serviceHandler = Get.find<ServiceHandler>();
      final profile = serviceHandler.profileData.value;
      final activeService = serviceHandler.activeOrLoggedInOnlineService;

      if (activeService == null || !activeService.isLoggedIn.value) {
        return _loginAsGuest();
      }

      String provider = 'anilist';
      String providerUserId = profile.id ?? '';
      String username = profile.name ?? 'Unknown';
      String? avatarUrl = profile.avatar;
      provider = serviceHandler.serviceType.value.name;

      Logger.i(
          'Logging in with provider=$provider, userId=$providerUserId, username=$username',
          'WATCHIUM');

      final response = await http.post(
        Uri.parse('$serverUrl/api/auth/login'),
        headers: {
          'Content-Type': 'application/json',
          if (_apiToken.isNotEmpty) 'X-API-Token': _apiToken,
        },
        body: jsonEncode({
          'provider': provider,
          'providerUserId': providerUserId,
          'username': username,
          'avatarUrl': avatarUrl,
        }),
      );

      if (response.statusCode != 200) {
        error.value = Get.context!.l10n.loginFailedDetail(response.statusCode.toString());
        Logger.w('Login failed: HTTP ${response.statusCode}', 'WATCHIUM');
        return false;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      _token = data['token'] as String;
      _userId = (data['user'] as Map<String, dynamic>)['id'] as String;
      error.value = '';
      Logger.i('Login successful, userId=$_userId', 'WATCHIUM');
      return true;
    } catch (e) {
      error.value = Get.context!.l10n.loginFailedDetail(e.toString());
      Logger.e('Login failed with exception', error: e, loggerName: 'WATCHIUM');
      return false;
    }
  }

  String _getOrCreateGuestUsername() {
    final saved = WatchiumKeys.guestUsername.get<String>('').trim();
    if (saved.isNotEmpty) return saved;
    final num = 1000 + Random().nextInt(9000);
    final generated = 'AnymeX-$num';
    WatchiumKeys.guestUsername.set(generated);
    return generated;
  }

  Future<bool> _loginAsGuest() async {
    try {
      final username = _getOrCreateGuestUsername();
      Logger.i('Logging in as guest username=$username', 'WATCHIUM');

      final response = await http.post(
        Uri.parse('$serverUrl/api/auth/guest'),
        headers: {
          'Content-Type': 'application/json',
          if (_apiToken.isNotEmpty) 'X-API-Token': _apiToken,
        },
        body: jsonEncode({'username': username}),
      );

      if (response.statusCode != 200) {
        error.value =
            Get.context!.l10n.loginFailedDetail(response.statusCode.toString());
        Logger.w('Guest login failed: HTTP ${response.statusCode}', 'WATCHIUM');
        return false;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      _token = data['token'] as String;
      _userId = (data['user'] as Map<String, dynamic>)['id'] as String;
      error.value = '';
      Logger.i('Guest login successful, userId=$_userId', 'WATCHIUM');
      return true;
    } catch (e) {
      error.value = Get.context!.l10n.loginFailedDetail(e.toString());
      Logger.e('Guest login failed with exception',
          error: e, loggerName: 'WATCHIUM');
      return false;
    }
  }

  void _connectSocket() {
    if (_socket?.connected == true) {
      Logger.d('Socket already connected, skipping', 'WATCHIUM');
      return;
    }

    _socket?.dispose();
    _socket = null;

    isConnecting.value = true;
    Logger.i('Connecting socket to $serverUrl/watch', 'WATCHIUM');

    _socket = io.io(
      '$serverUrl/watch',
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .setAuth({
            'token': _token,
            if (_apiToken.isNotEmpty) 'apiToken': _apiToken,
          })
          .build(),
    );

    _socket!.on('connect', (_) {
      isConnected.value = true;
      isConnecting.value = false;
      isReconnecting.value = false;
      error.value = '';
      Logger.i('Socket connected (id=${_socket?.id})', 'WATCHIUM');

      final pendingRoom = _currentRoomCode;
      if (pendingRoom != null && roomState.value != null) {
        Logger.i(
            'Auto-rejoining room $pendingRoom after reconnect', 'WATCHIUM');
        _socket!.emit('party:join', {
          'code': pendingRoom,
          if (_roomPassword != null) 'password': _roomPassword,
        });
      }

      _startPingLoop();
      _updateInRoom();
    });

    _socket!.on('disconnect', (_) {
      isConnected.value = false;
      _stopHeartbeat();
      _stopPingLoop();
      if (_currentRoomCode != null) {
        isReconnecting.value = true;
      }
      _updateInRoom();
      Logger.w('Socket disconnected', 'WATCHIUM');
    });

    _socket!.on('connect_error', (err) {
      isConnected.value = false;
      isConnecting.value = false;
      error.value = 'Connection failed';

      _failJoinCompleter('Connection failed');
      _updateInRoom();
      Logger.e('Socket connect error', error: err, loggerName: 'WATCHIUM');
    });

    _socket!.on('party:state', (data) {
      final state = WatchiumRoomState.fromJson(data as Map<String, dynamic>);
      roomState.value = state;
      hasPassword.value = data['hasPassword'] as bool? ?? false;
      _isHost = state.hostUserId == _userId;
      isHost.value = _isHost;
      _syncLocalReady(state.members);
      _currentRoomCode = state.code;
      _updateInRoom();
      Logger.d(
          'party:state received, host=${state.hostUserId}, members=${state.members.length}, code=${state.code}',
          'WATCHIUM');

      _joinCompleter?.complete(true);
      _joinCompleter = null;
      isJoining.value = false;
    });

    _socket!.on('party:sync', (data) {
      final playback = data as Map<String, dynamic>;
      final pb = playback['playback'] as Map<String, dynamic>;
      final current = roomState.value;
      if (current == null) return;
      roomState.value = current.copyWith(
        playback: WatchiumPlayback.fromJson(pb),
      );
      Logger.d(
          'party:sync received, positionSec=${pb['positionSec']}, isPlaying=${pb['isPlaying']}',
          'WATCHIUM');
    });

    _socket!.on('party:content', (data) {
      final contentData = data as Map<String, dynamic>;
      final content = WatchiumAnimeContent.fromJson(
          contentData['content'] as Map<String, dynamic>);
      final playback = WatchiumPlayback.fromJson(
          contentData['playback'] as Map<String, dynamic>);
      final current = roomState.value;
      if (current == null) return;
      roomState.value = current.copyWith(
        content: content,
        playback: playback,
      );
      Logger.d(
          'party:content received, anime=${content.animeTitle}, episode=${content.episodeNumber}',
          'WATCHIUM');
    });

    _socket!.on('party:member', (data) {
      final memberData = data as Map<String, dynamic>;
      final current = roomState.value;
      if (current == null) return;
      final members = (memberData['members'] as List)
          .map((e) => WatchiumMember.fromJson(e as Map<String, dynamic>))
          .toList();
      final newHostUserId =
          memberData['hostUserId'] as String? ?? current.hostUserId;
      roomState.value = current.copyWith(
        hostUserId: newHostUserId,
        members: members,
      );

      final nowHost = newHostUserId == _userId;
      if (nowHost != _isHost) {
        _isHost = nowHost;
        isHost.value = nowHost;
        Logger.i('Host role changed: isHost=$nowHost', 'WATCHIUM');
      }
      _syncLocalReady(members);
      _handleMemberChanges(current.members, members);
      Logger.d('party:member received, ${members.length} members', 'WATCHIUM');
    });

    _socket!.on('party:history', (data) {
      final messages = (data as Map<String, dynamic>)['messages'] as List;
      if (messages.isNotEmpty) {
        final existingByClientId = <String, WatchiumChatMessage>{
          for (final m in chatMessages) m.clientId: m,
        };
        for (final raw in messages) {
          final parsed =
              WatchiumChatMessage.fromJson(raw as Map<String, dynamic>);
          existingByClientId.putIfAbsent(parsed.clientId, () => parsed);
        }
        final merged = existingByClientId.values.toList()
          ..sort((a, b) => a.ts.compareTo(b.ts));
        if (merged.length > 100) {
          merged.removeRange(0, merged.length - 100);
        }
        chatMessages.assignAll(merged);
        Logger.i(
            'party:history: loaded ${messages.length} messages', 'WATCHIUM');
      }
    });

    _socket!.on('party:chat', (data) {
      final msg = WatchiumChatMessage.fromJson(data as Map<String, dynamic>);
      if (chatMessages.any((m) => m.clientId == msg.clientId)) {
        return;
      }
      chatMessages.add(msg);
      if (chatMessages.length > 100) chatMessages.removeAt(0);
      if (!isPartyPaneOpened.value && msg.userId != _userId) {
        unreadChatCount.value++;
      }
      Logger.d('party:chat from ${msg.username}: "${msg.text}"', 'WATCHIUM');
    });

    _socket!.on('party:reaction', (data) {
      final r = WatchiumReaction.fromJson(data as Map<String, dynamic>);
      reactions.add(r);
      if (reactions.length > 50) reactions.removeAt(0);
      Future.delayed(const Duration(seconds: 3), () {
        reactions.remove(r);
      });
      Logger.d('party:reaction from ${r.username}: ${r.emoji}', 'WATCHIUM');
    });

    _socket!.on('party:error', (data) {
      final errData = data as Map<String, dynamic>;
      final errCode = errData['code'] as String? ?? '';
      final errMsg = errData['message'] as String? ?? Get.context!.l10n.unknownErrorShort;
      error.value = errMsg;
      Logger.w(
          'party:error received: code=$errCode, message=$errMsg', 'WATCHIUM');

      if (errCode == 'RATE_LIMITED') {
        warningSnackBar(
          errMsg,
          title: Get.context!.l10n.rateLimited,
          duration: 4000,
        );
      }

      if (errCode == 'JOIN_FAILED') {
        _failJoinCompleter(errMsg);

        if (_joinCompleter == null && roomState.value != null) {
          Logger.w('Auto-rejoin failed, clearing stale room state', 'WATCHIUM');
          _leaveRoomInternal();
        }
      }
    });

    _socket!.on('party:settings', (data) {
      final settingsData = data as Map<String, dynamic>;
      final settings = settingsData['settings'] as Map<String, dynamic>;
      final current = roomState.value;
      if (current == null) return;
      final changedByKey = settingsData['changedByKey'] as String?;
      final changedBy = settingsData['changedBy'] as String?;
      final newChatDisabled =
          settings['chatDisabled'] as bool? ?? current.chatDisabled;
      final newAnnouncementMode =
          settings['announcementMode'] as bool? ?? current.announcementMode;
      roomState.value = current.copyWith(
        onlyHostControls:
            settings['onlyHostControls'] as bool? ?? current.onlyHostControls,
        chatDisabled: newChatDisabled,
        announcementMode: newAnnouncementMode,
      );
      Logger.i(
          'party:settings: chatDisabled=$newChatDisabled, announcementMode=$newAnnouncementMode (changedBy=$changedBy, key=$changedByKey)',
          'WATCHIUM');
    });

    _socket!.on('party:closed', (data) {
      final reason =
          (data as Map<String, dynamic>)['reason'] as String? ?? 'closed';
      _leaveRoomInternal();
      error.value = 'Room $reason';
      Logger.w('party:closed, reason=$reason', 'WATCHIUM');
    });

    _socket!.connect();
    Logger.d('Socket connect() called', 'WATCHIUM');
  }

  void _handleMemberChanges(
      List<WatchiumMember> oldMembers, List<WatchiumMember> newMembers) {
    if (oldMembers.isEmpty || newMembers.isEmpty) return;
    final oldIds = oldMembers.map((m) => m.userId).toSet();
    final newIds = newMembers.map((m) => m.userId).toSet();

    if (WatchiumKeys.notifyOnMemberJoin.get<bool>(true)) {
      for (final m in newMembers) {
        if (!oldIds.contains(m.userId) && m.userId != _userId) {
          infoSnackBar(Get.context!.l10n.joinedTheParty(m.username.toString()), title: Get.context!.l10n.newMember);
        }
      }
    }

    if (WatchiumKeys.notifyOnMemberLeave.get<bool>(true)) {
      for (final m in oldMembers) {
        if (!newIds.contains(m.userId) && m.userId != _userId) {
          infoSnackBar(Get.context!.l10n.leftTheParty(m.username.toString()), title: Get.context!.l10n.memberLeft);
        }
      }
    }
  }

  void _failJoinCompleter(String message) {
    if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
      _joinCompleter!.complete(false);
    }
    _joinCompleter = null;
    isJoining.value = false;

    if (roomState.value == null) {
      _currentRoomCode = null;
      _roomPassword = null;
      _pendingPassword = null;
      _updateInRoom();
    }
  }

  Future<String?> createRoom({
    required String animeTitle,
    required int episodeNumber,
    int? anilistId,
    int? malId,
    int? simklId,
    String? animeCoverImage,
    String? animePosterImage,
    int? seasonNumber,
    int? totalEpisodes,
    List<WatchiumAnimeServer>? availableServers,
    int maxMembers = 10,
    String? password,
  }) async {
    if (isJoining.value) {
      Logger.w('Create room skipped: already joining', 'WATCHIUM');
      return null;
    }

    final hasOnlyLocalServers = availableServers != null &&
        availableServers.isNotEmpty &&
        availableServers.every((s) =>
            (s.url?.contains('127.0.0.1') ?? false) ||
            (s.url?.contains('localhost') ?? false));
    final serversToSend = hasOnlyLocalServers
        ? <WatchiumAnimeServer>[]
        : (availableServers ?? const <WatchiumAnimeServer>[]);
    if (hasOnlyLocalServers) {
      Logger.i('Creating sync-only room for local/proxy stream', 'WATCHIUM');
    }

    Logger.i('Creating room: anime="$animeTitle", episode=$episodeNumber',
        'WATCHIUM');
    try {
      final ok = await login();
      if (!ok) return null;

      final response = await http.post(
        Uri.parse('$serverUrl/api/watch-party'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_token',
          if (_apiToken.isNotEmpty) 'X-API-Token': _apiToken,
        },
        body: jsonEncode({
          'content': {
            'animeId': anilistId?.toString() ?? malId?.toString() ?? '',
            'animeTitle': animeTitle,
            'episodeNumber': episodeNumber,
            'anilistId': anilistId,
            'malId': malId,
            'simklId': simklId,
            'animeCoverImage': animeCoverImage,
            'animePosterImage': animePosterImage,
            'seasonNumber': seasonNumber,
            'totalEpisodes': totalEpisodes,
            'availableServers': serversToSend.map((e) => e.toJson()).toList(),
          },
          'maxMembers': maxMembers,
          if (password != null && password.isNotEmpty) 'password': password,
        }),
      );

      if (response.statusCode != 201 && response.statusCode != 200) {
        error.value = Get.context!.l10n.failedToCreateRoom;
        Logger.w('Create room failed: HTTP ${response.statusCode}', 'WATCHIUM');
        return null;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final code = data['code'] as String;
      roomCode.value = code;
      Logger.i('Room created, code=$code', 'WATCHIUM');

      _pendingPassword =
          (password != null && password.trim().isNotEmpty) ? password.trim() : null;
      _connectSocket();
      final joined = await _waitForJoin(code);
      if (!joined) {
        Logger.w(
            'Failed to join created room $code: ${error.value}', 'WATCHIUM');
        return null;
      }

      Logger.i('Joined room $code as host', 'WATCHIUM');
      return code;
    } catch (e) {
      error.value = Get.context!.l10n.failedToCreateRoomDetail(e.toString());
      Logger.e('Create room exception', error: e, loggerName: 'WATCHIUM');
      return null;
    }
  }

  Future<bool> joinRoom(String code, {String? password}) async {
    final normalizedCode = code.trim().toUpperCase();
    final normalizedPassword =
        (password != null && password.trim().isNotEmpty)
            ? password.trim()
            : null;
    Logger.i('Joining room: code=$normalizedCode', 'WATCHIUM');
    if (isJoining.value || _joinCompleter != null) {
      Logger.w('Join room $normalizedCode skipped: already joining', 'WATCHIUM');
      error.value = 'Already joining a room, please wait';
      return false;
    }
    try {
      final ok = await login();
      if (!ok) return false;

      if (_currentRoomCode == normalizedCode &&
          inRoom.value &&
          roomState.value != null) {
        Logger.d('Already in room $normalizedCode', 'WATCHIUM');
        error.value = 'You are already in this room';
        return false;
      }

      if (_currentRoomCode != null && _currentRoomCode != normalizedCode) {
        Logger.i(
            'Already in room $_currentRoomCode, cannot join $normalizedCode',
            'WATCHIUM');
        error.value = Get.context!.l10n.alreadyInAnotherRoom;
        return false;
      }

      roomCode.value = normalizedCode;
      _pendingPassword = normalizedPassword;
      _connectSocket();

      final joined = await _waitForJoin(normalizedCode);
      if (!joined) {
        Logger.w('Join room $normalizedCode failed: ${error.value}', 'WATCHIUM');
        return false;
      }

      Logger.i('Join room $normalizedCode successful', 'WATCHIUM');
      return true;
    } catch (e) {
      error.value = Get.context!.l10n.failedToJoinRoomDetail(e.toString());
      Logger.e('Join room exception', error: e, loggerName: 'WATCHIUM');
      return false;
    }
  }

  Future<bool> _waitForJoin(String code) async {
    if (_joinCompleter != null) {
      Logger.w('_waitForJoin skipped: join already in progress for $code',
          'WATCHIUM');
      return false;
    }
    if (_socket?.connected != true) {
      Logger.d('Waiting for socket to connect...', 'WATCHIUM');
      for (int i = 0; i < 50; i++) {
        await Future.delayed(const Duration(milliseconds: 200));
        if (_socket?.connected == true) break;
        if (error.value == 'Connection failed') {
          error.value = Get.context!.l10n.failedToConnectToServer;
          return false;
        }
      }
      if (_socket?.connected != true) {
        error.value = Get.context!.l10n.failedToConnectToServer;
        return false;
      }
    }

    _joinCompleter = Completer<bool>();
    isJoining.value = true;
    error.value = '';

    Logger.d('Emitting party:join for code=$code', 'WATCHIUM');
    _socket!.emitWithAck('party:join', {
      'code': code,
      if (_pendingPassword != null) 'password': _pendingPassword,
    });

    _roomPassword = _pendingPassword;
    _pendingPassword = null;

    final result =
        await _joinCompleter!.future.timeout(_joinTimeout, onTimeout: () {
      Logger.w('Join timed out for code=$code', 'WATCHIUM');
      return false;
    });

    if (!result) {
      isJoining.value = false;
      _joinCompleter = null;

      if (roomState.value == null || roomState.value!.code != code) {
        _currentRoomCode = null;
        _roomPassword = null;
        _pendingPassword = null;
        _updateInRoom();
      }
    }

    return result;
  }

  void leaveRoom() {
    Logger.i('Leaving room $_currentRoomCode', 'WATCHIUM');
    if (_currentRoomCode == null) return;
    _socket?.emit('party:leave', {'code': _currentRoomCode});
    _leaveRoomInternal();

    _socket?.disconnect();
  }

  void leaveRoomAndClosePlayer() {
    leaveRoom();
    Get.back();
  }

  void forceLeaveRoom() {
    Logger.w('Force leaving room $_currentRoomCode (local only)', 'WATCHIUM');
    _joinCompleter?.complete(false);
    _joinCompleter = null;
    isJoining.value = false;
    _leaveRoomInternal();
  }

  void _leaveRoomInternal() {
    _stopHeartbeat();
    _stopPingLoop();
    _currentRoomCode = null;
    _roomPassword = null;
    _isHost = false;
    isHost.value = false;
    inRoom.value = false;
    isJoining.value = false;
    isReconnecting.value = false;
    isPartyPaneOpened.value = false;
    unreadChatCount.value = 0;
    rttMs.value = 0;
    isReady.value = false;
    roomCode.value = '';
    roomState.value = null;
    chatMessages.clear();
    reactions.clear();
    error.value = '';
    Logger.d('Room state cleared (leave internal)', 'WATCHIUM');
  }

  void disconnect() {
    Logger.i('Disconnecting Watchium service', 'WATCHIUM');
    leaveRoom();
    _socket?.dispose();
    _socket = null;
    isConnected.value = false;
    inRoom.value = false;
    _token = null;
    _userId = null;
  }

  void sendControl(String action, {double? positionSec, double? rate}) {
    if (!canControlPlayback) {
      Logger.w(
          'sendControl skipped: not allowed to control (action=$action)',
          'WATCHIUM');
      return;
    }
    Logger.d(
        'sendControl: action=$action, positionSec=$positionSec, rate=$rate',
        'WATCHIUM');
    _socket?.emit('party:control', {
      'code': _currentRoomCode,
      'action': action,
      if (positionSec != null) 'positionSec': positionSec,
      if (rate != null) 'rate': rate,
    });
  }

  void sendPlay() {
    Logger.d('sendPlay', 'WATCHIUM');
    sendControl('play');
  }

  void sendPause() {
    Logger.d('sendPause', 'WATCHIUM');
    sendControl('pause');
  }

  void sendSeek(double positionSec) {
    Logger.d('sendSeek: $positionSec', 'WATCHIUM');
    sendControl('seek', positionSec: positionSec);
  }

  void sendRate(double rate) {
    Logger.d('sendRate: $rate', 'WATCHIUM');
    sendControl('rate', rate: rate);
  }

  void sendHeartbeat(double positionSec, bool isPlaying) {
    if (!canControlPlayback) {
      Logger.w('sendHeartbeat skipped: not allowed to control', 'WATCHIUM');
      return;
    }
    _socket?.emit('party:heartbeat', {
      'code': _currentRoomCode,
      'positionSec': positionSec,
      'isPlaying': isPlaying,
    });
  }

  void setReady(bool ready) {
    if (_currentRoomCode == null) return;
    isReady.value = ready;
    _socket?.emit('party:ready', {
      'code': _currentRoomCode,
      'ready': ready,
    });
  }

  void _syncLocalReady(List<WatchiumMember> members) {
    if (_userId == null) return;
    final me = members.where((m) => m.userId == _userId);
    if (me.isNotEmpty && me.first.ready != null) {
      isReady.value = me.first.ready!;
    }
  }

  void _startPingLoop() {
    _stopPingLoop();
    _pingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_currentRoomCode == null || _socket?.connected != true) return;
      final sentAt = DateTime.now().millisecondsSinceEpoch;
      _socket?.emitWithAck(
        'party:ping',
        {'code': _currentRoomCode, 'clientTimeMs': sentAt},
        ack: (data) {
          final now = DateTime.now().millisecondsSinceEpoch;
          final rtt = (now - sentAt).clamp(0, 10000);
          rttMs.value = rtt;
        },
      );
    });
  }

  void _stopPingLoop() {
    _pingTimer?.cancel();
    _pingTimer = null;
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    Logger.d('Heartbeat stopped', 'WATCHIUM');
  }

  void kickMember(String targetUserId) {
    if (_currentRoomCode == null || !_isHost) {
      Logger.w('kickMember skipped: not in room or not host', 'WATCHIUM');
      return;
    }
    Logger.i('kickMember: target=$targetUserId', 'WATCHIUM');
    _socket?.emit('party:kick', {
      'code': _currentRoomCode,
      'targetUserId': targetUserId,
    });
  }

  void transferHost(String targetUserId) {
    if (_currentRoomCode == null || !_isHost) {
      Logger.w('transferHost skipped: not in room or not host', 'WATCHIUM');
      return;
    }
    Logger.i('transferHost: target=$targetUserId', 'WATCHIUM');
    _socket?.emit('party:transfer-host', {
      'code': _currentRoomCode,
      'targetUserId': targetUserId,
    });
  }

  void promoteCohost(String targetUserId) {
    if (_currentRoomCode == null || !_isHost) {
      Logger.w('promoteCohost skipped: not in room or not host', 'WATCHIUM');
      return;
    }
    Logger.i('promoteCohost: target=$targetUserId', 'WATCHIUM');
    _socket?.emit('party:promote-cohost', {
      'code': _currentRoomCode,
      'targetUserId': targetUserId,
    });
  }

  void demoteCohost(String targetUserId) {
    if (_currentRoomCode == null || !_isHost) {
      Logger.w('demoteCohost skipped: not in room or not host', 'WATCHIUM');
      return;
    }
    Logger.i('demoteCohost: target=$targetUserId', 'WATCHIUM');
    _socket?.emit('party:demote-cohost', {
      'code': _currentRoomCode,
      'targetUserId': targetUserId,
    });
  }

  void setContent(WatchiumAnimeContent content) {
    if (_currentRoomCode == null || !_isHost) {
      Logger.w('setContent skipped: not in room or not host', 'WATCHIUM');
      return;
    }
    Logger.d(
        'setContent: anime=${content.animeTitle}, episode=${content.episodeNumber}',
        'WATCHIUM');
    _socket?.emit('party:content', {
      'code': _currentRoomCode,
      'content': content.toJson(),
    });
  }

  void selectServer(String serverId) {
    if (_currentRoomCode == null) {
      Logger.w('selectServer skipped: not in room', 'WATCHIUM');
      return;
    }
    Logger.d('selectServer: serverId=$serverId', 'WATCHIUM');
    _socket?.emit('party:server-select', {
      'code': _currentRoomCode,
      'serverId': serverId,
    });
  }

  void sendChat(String text) {
    if (_currentRoomCode == null) return;
    _lastClientId = DateTime.now().millisecondsSinceEpoch.toString();
    Logger.d('sendChat: "$text" (clientId=$_lastClientId)', 'WATCHIUM');
    _socket?.emit('party:chat', {
      'code': _currentRoomCode,
      'text': text,
      'clientId': _lastClientId,
    });
  }

  void toggleChatSetting(String key, bool value) {
    if (_currentRoomCode == null) return;
    Logger.i('toggleChatSetting: $key=$value', 'WATCHIUM');
    _socket?.emit('party:toggle-chat', {
      'code': _currentRoomCode,
      'key': key,
      'value': value,
    });
  }

  void sendReaction(String emoji) {
    if (_currentRoomCode == null) return;
    _lastClientId = DateTime.now().millisecondsSinceEpoch.toString();
    Logger.d('sendReaction: $emoji', 'WATCHIUM');
    _socket?.emit('party:reaction', {
      'code': _currentRoomCode,
      'emoji': emoji,
      'clientId': _lastClientId,
    });
  }

  final RxList<WatchiumRoomState> publicRooms = RxList();
  final RxBool isLoadingRooms = false.obs;

  Future<List<WatchiumRoomState>> listRooms() async {
    Logger.d('Listing public rooms', 'WATCHIUM');
    try {
      final ok = await login();
      if (!ok) return [];

      final response = await http.get(
        Uri.parse('$serverUrl/api/watch-party'),
        headers: {
          'Authorization': 'Bearer $_token',
          if (_apiToken.isNotEmpty) 'X-API-Token': _apiToken,
        },
      );

      if (response.statusCode != 200) {
        Logger.w('List rooms failed: HTTP ${response.statusCode}', 'WATCHIUM');
        return [];
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final rooms = (data['rooms'] as List)
          .map((e) => WatchiumRoomState.fromJson(e as Map<String, dynamic>))
          .toList();
      publicRooms.assignAll(rooms);
      Logger.i('List rooms: ${rooms.length} rooms found', 'WATCHIUM');
      return rooms;
    } catch (e) {
      error.value = Get.context!.l10n.failedToListRooms(e.toString());
      Logger.e('List rooms exception', error: e, loggerName: 'WATCHIUM');
      return [];
    }
  }

  Future<WatchiumRoomState?> getRoomInfo(String code) async {
    final normalizedCode = code.trim().toUpperCase();
    Logger.d('Getting room info for code=$normalizedCode', 'WATCHIUM');
    try {
      final ok = await login();
      if (!ok) return null;

      final response = await http.get(
        Uri.parse('$serverUrl/api/watch-party/$normalizedCode'),
        headers: {
          'Authorization': 'Bearer $_token',
          if (_apiToken.isNotEmpty) 'X-API-Token': _apiToken,
        },
      );

      if (response.statusCode != 200) {
        Logger.w(
            'Get room info failed: HTTP ${response.statusCode}', 'WATCHIUM');
        return null;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      Logger.d('Room info retrieved for code=$normalizedCode', 'WATCHIUM');
      return WatchiumRoomState.fromJson(data);
    } catch (e) {
      Logger.e('Get room info exception', error: e, loggerName: 'WATCHIUM');
      return null;
    }
  }

  final RxString pendingDeepLinkCode = ''.obs;
  Completer<bool>? _deepLinkJoinCompleter;

  Future<bool> handleDeepLinkJoin(String code, {String? password}) async {
    final normalizedCode = code.trim().toUpperCase();
    final suppliedPassword = password?.trim() ?? '';
    Logger.i('Deep link join: code=$normalizedCode', 'WATCHIUM');

    if (suppliedPassword.isNotEmpty) {
      return joinRoom(normalizedCode, password: suppliedPassword);
    }

    final info = await getRoomInfo(normalizedCode);
    if (info == null) {
      error.value = 'Room not found or expired';
      return false;
    }

    if (!info.hasPassword) {
      final ok = await joinRoom(normalizedCode);
      if (ok) return true;

      final joinErr = error.value;
      if (joinErr == 'Incorrect password' ||
          joinErr == 'Password required' ||
          joinErr.toLowerCase().contains('password')) {
        Logger.i(
            'Deep link join: room $normalizedCode requires a password on join, routing to Active Rooms flow',
            'WATCHIUM');
        pendingDeepLinkCode.value = normalizedCode;
        _deepLinkJoinCompleter = Completer<bool>();
        return await _deepLinkJoinCompleter!.future;
      }
      return false;
    }

    if (_currentRoomCode == normalizedCode &&
        inRoom.value &&
        roomState.value != null) {
      return true;
    }
    Logger.i(
        'Deep link join: room $normalizedCode requires a password, routing to Active Rooms flow',
        'WATCHIUM');
    error.value = 'Password required';
    pendingDeepLinkCode.value = normalizedCode;
    _deepLinkJoinCompleter = Completer<bool>();

    final result = await _deepLinkJoinCompleter!.future;
    return result;
  }

  void completeDeepLinkJoin(bool success) {
    if (_deepLinkJoinCompleter != null &&
        !_deepLinkJoinCompleter!.isCompleted) {
      _deepLinkJoinCompleter!.complete(success);
    }
    _deepLinkJoinCompleter = null;
    pendingDeepLinkCode.value = '';
  }

  @override
  void onClose() {
    Logger.d('WatchiumService onClose', 'WATCHIUM');
    _paneUnreadWorker?.dispose();
    _stopPingLoop();
    disconnect();
    super.onClose();
  }
}
