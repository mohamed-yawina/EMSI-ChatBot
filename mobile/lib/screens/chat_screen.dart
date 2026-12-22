import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_models.dart';
import '../models/conversation_models.dart';
import '../services/chat_api_service.dart';
import '../services/conversation_repository.dart';
import '../services/image_selection_service.dart';
import '../services/voice_service.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/approval_dialog.dart';
import '../widgets/chat_shell_widgets.dart';
import '../widgets/personal_dashboard.dart';
import 'campus_map_screen.dart';
import 'connectivity_screen.dart';
import 'voice_avatar_screen.dart';
import 'live_camera_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/emsi_brand.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    this.client,
    this.apiBaseUrl,
    this.profileEmail,
    this.onProfile,
    this.supabaseClient,
    this.conversationRepository,
    this.accessTokenProvider,
    this.imagePicker,
    this.cameraCapture,
    this.voiceService,
    this.themeMode = ThemeMode.light,
    this.onThemeModeChanged,
  });

  final http.Client? client;
  final String? apiBaseUrl;
  final String? profileEmail;
  final VoidCallback? onProfile;
  final SupabaseClient? supabaseClient;
  final ConversationRepository? conversationRepository;
  final String? Function()? accessTokenProvider;
  final ChatImagePicker? imagePicker;
  final ChatCameraCapture? cameraCapture;
  final ChatVoiceService? voiceService;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  final List<ConversationSummary> _conversations = [];
  final ConversationMemory _conversationMemory = ConversationMemory();
  late final ConversationRepository? _repository =
      widget.conversationRepository ??
      (widget.supabaseClient == null
          ? null
          : SupabaseConversationRepository(
              widget.supabaseClient!,
              imageBaseUrl: widget.apiBaseUrl,
            ));
  late final ChatApiService _api = ChatApiService(
    client: widget.client,
    baseUrl: widget.apiBaseUrl,
  );

  bool _isLoading = false;
  bool _isPickingImage = false;
  bool _includeImages = false;
  bool _agentic = false;
  bool _loadingAgentic = false;
  bool _isLoadingConversations = false;
  bool _conversationReloadQueued = false;
  bool _isCreatingConversation = false;
  bool _isLoadingMessages = false;
  bool _showArchived = false;
  bool _favoritesOnly = false;
  bool _dashboardVisible = true;
  bool _transientChatVisible = false;
  bool _hasMoreConversations = false;
  String _searchQuery = '';
  String? _activeConversationId;
  DashboardStats? _dashboardStats;
  String? _conversationsError;
  Timer? _searchDebounce;
  late final ChatImagePicker _imagePicker =
      widget.imagePicker ?? PlatformChatImagePicker();
  SelectedChatImage? _selectedImage;
  late final ChatVoiceService _voice =
      widget.voiceService ?? PlatformChatVoiceService();
  bool _listening = false;
  bool _listeningStarted = false;
  ChatMessage? _speaking;
  bool _speechStarted = false;
  VoicePlaybackCue? _speechCue;
  int _voiceEpoch = 0;
  Future<void>? _voiceCleanup;
  bool _avatarVisible = false;
  String? _avatarError;
  ChatMessage? _speechRetryMessage;
  bool _avatarAutoSpeak = true;
  bool _avatarContinuous = false;
  bool _voiceForeground = true;
  int _avatarEpoch = 0;
  Timer? _voiceResumeTimer;

  static const String _screenKey = 'chat-workspace';

  bool get _isDarkMode => widget.themeMode == ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_repository != null) _loadConversations();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _voiceEpoch++;
    _voiceResumeTimer?.cancel();
    if (_listening || _speaking != null) unawaited(_cancelVoicePlatform());
    _api.dispose();
    _searchDebounce?.cancel();
    _controller.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _resetConversation() {
    if (_isLoading || _isLoadingMessages || _isCreatingConversation || _isPickingImage) return;
    _stopVoice();
    if (_repository != null) {
      _createConversation();
      return;
    }
    _controller.clear();
    _conversationMemory.clear();
    setState(_messages.clear);
    _scrollToBottom();
  }

  Future<void> _createConversation() async {
    final repository = _repository;
    if (repository == null ||
        _isCreatingConversation ||
        _isLoadingMessages ||
        _isLoading ||
        _isPickingImage) {
      return;
    }
    _stopVoice();
    setState(() {
      _isCreatingConversation = true;
      _conversationsError = null;
    });
    try {
      final created = await repository.createConversation();
      if (!mounted) return;
      setState(() {
        _activeConversationId = created.id;
        _controller.clear();
        _selectedImage = null;
        _messages.clear();
        _conversationMemory.clear();
        _showArchived = false;
        _favoritesOnly = false;
        _dashboardVisible = false;
        _transientChatVisible = false;
        _isCreatingConversation = false;
      });
      await _loadConversations();
    } on ConversationRepositoryException catch (error) {
      if (mounted) _showNotice(error.message);
    } finally {
      if (mounted) setState(() => _isCreatingConversation = false);
    }
  }

  Future<void> _loadConversations({
    bool loadStats = true,
    bool append = false,
  }) async {
    final repository = _repository;
    if (repository == null) return;
    if (_isLoadingConversations) {
      _conversationReloadQueued = true;
      return;
    }
    final offset = append ? _conversations.length : 0;
    setState(() {
      _isLoadingConversations = true;
      _conversationsError = null;
    });
    try {
      final rows = await repository.listConversations(
        query: _searchQuery,
        archived: _showArchived,
        favoritesOnly: _favoritesOnly,
        offset: offset,
      );
      final stats = loadStats ? await repository.loadStats() : _dashboardStats;
      if (!mounted) return;
      setState(() {
        if (append) {
          _conversations.addAll(rows);
        } else {
          _conversations
            ..clear()
            ..addAll(rows);
        }
        _hasMoreConversations = rows.length == 30;
        _dashboardStats = stats;
      });
    } on ConversationRepositoryException catch (error) {
      if (mounted) setState(() => _conversationsError = error.message);
    } finally {
      if (mounted) {
        setState(() => _isLoadingConversations = false);
        if (_conversationReloadQueued) {
          _conversationReloadQueued = false;
          scheduleMicrotask(() => _loadConversations(loadStats: false));
        }
      }
    }
  }

  void _loadMoreConversations() {
    if (!_isLoadingConversations && _hasMoreConversations) {
      _loadConversations(loadStats: false, append: true);
    }
  }

  void _onSearchChanged(String value) {
    _searchQuery = value;
    if (value.isEmpty && _searchController.text.isNotEmpty) {
      _searchController.clear();
    }
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 300),
      () => _loadConversations(loadStats: false),
    );
    setState(() {});
  }

  void _showDashboard() {
    if (_isLoading || _isPickingImage || _isLoadingMessages || _isCreatingConversation) return;
    _stopVoice();
    setState(() {
      _activeConversationId = null;
      _controller.clear();
      _selectedImage = null;
      _dashboardVisible = true;
      _transientChatVisible = false;
      _showArchived = false;
      _favoritesOnly = false;
      _messages.clear();
      _conversationMemory.clear();
    });
    _loadConversations();
  }

  void _showHistory() {
    if (_isLoading || _isPickingImage || _isLoadingMessages || _isCreatingConversation) return;
    _stopVoice();
    setState(() {
      _activeConversationId = null;
      _controller.clear();
      _selectedImage = null;
      _dashboardVisible = false;
      _transientChatVisible = false;
      _showArchived = false;
      _favoritesOnly = false;
      _messages.clear();
      _conversationMemory.clear();
    });
    _loadConversations();
  }

  void _showFavorites() {
    if (_isLoading || _isPickingImage || _isLoadingMessages || _isCreatingConversation) return;
    _stopVoice();
    setState(() {
      _activeConversationId = null;
      _controller.clear();
      _selectedImage = null;
      _dashboardVisible = false;
      _transientChatVisible = false;
      _showArchived = false;
      _favoritesOnly = true;
      _messages.clear();
      _conversationMemory.clear();
    });
    _loadConversations(loadStats: false);
  }

  void _setArchivedFilter(bool value) {
    if (_isLoading || _isPickingImage || _isLoadingMessages || _isCreatingConversation) return;
    _stopVoice();
    setState(() {
      _activeConversationId = null;
      _controller.clear();
      _selectedImage = null;
      _dashboardVisible = false;
      _transientChatVisible = false;
      _showArchived = value;
      _favoritesOnly = false;
      _messages.clear();
      _conversationMemory.clear();
    });
    _loadConversations(loadStats: false);
  }

  Future<void> _openConversation(ConversationSummary conversation) async {
    final repository = _repository;
    if (repository == null || _isLoading || _isPickingImage || _isLoadingMessages || _isCreatingConversation) return;
    _stopVoice();
    setState(() {
      _isLoadingMessages = true;
      _conversationsError = null;
    });
    try {
      final messages = await repository.loadMessages(conversation.id);
      if (!mounted) return;
      _conversationMemory.clear();
      String? pendingQuestion;
      for (final message in messages) {
        if (message.isUser) {
          pendingQuestion = message.text;
        } else if (pendingQuestion != null && !message.isError) {
          _conversationMemory.recordExchange(pendingQuestion, message.text);
          pendingQuestion = null;
        }
      }
      setState(() {
        if (_activeConversationId != conversation.id) _controller.clear();
        _activeConversationId = conversation.id;
        _selectedImage = null;
        _dashboardVisible = false;
        _transientChatVisible = false;
        _messages
          ..clear()
          ..addAll(messages);
        _showArchived = false;
        _favoritesOnly = false;
      });
      _scrollToBottom();
    } on ConversationRepositoryException catch (error) {
      if (mounted) _showNotice(error.message);
    } finally {
      if (mounted) setState(() => _isLoadingMessages = false);
    }
  }

  Future<void> _renameConversation(ConversationSummary conversation) async {
    final title = await showDialog<String>(
      context: context,
      builder: (_) =>
          _RenameConversationDialog(initialTitle: conversation.title),
    );
    if (!mounted || title == null) return;
    final trimmed = title.trim();
    if (trimmed.isEmpty || trimmed.length > 120) {
      _showNotice('Le titre doit contenir entre 1 et 120 caractères.');
      return;
    }
    try {
      await _repository!.rename(conversation.id, trimmed);
      if (!mounted) return;
      await _loadConversations();
    } on ConversationRepositoryException catch (error) {
      if (mounted) _showNotice(error.message);
    }
  }

  Future<void> _deleteConversation(ConversationSummary conversation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer la conversation ?'),
        content: const Text(
          'La conversation et ses messages seront supprimés définitivement.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repository!.delete(conversation.id);
      if (_activeConversationId == conversation.id) _showDashboard();
      await _loadConversations();
    } on ConversationCleanupException catch (error) {
      if (mounted) {
        await _loadConversations();
        _showNotice(error.message);
      }
    } on ConversationRepositoryException catch (error) {
      if (mounted) _showNotice(error.message);
    }
  }

  Future<void> _toggleArchive(ConversationSummary conversation) async {
    try {
      await _repository!.setArchived(conversation.id, !conversation.isArchived);
      if (_activeConversationId == conversation.id &&
          !conversation.isArchived) {
        _showDashboard();
      }
      await _loadConversations();
    } on ConversationRepositoryException catch (error) {
      if (mounted) _showNotice(error.message);
    }
  }

  Future<void> _toggleFavorite(ConversationSummary conversation) async {
    try {
      await _repository!.setFavorite(conversation.id, !conversation.isFavorite);
      await _loadConversations();
    } on ConversationRepositoryException catch (error) {
      if (mounted) _showNotice(error.message);
    }
  }

  void _showNotice(String text) {
    if (_avatarVisible && mounted) {
      setState(() {
        _avatarError = text;
        _speechRetryMessage = null;
      });
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _cancelVoicePlatform() async {
    try {
      await _voice.cancel();
    } catch (_) {
      /* Permission may have been revoked. */
    }
    try {
      await _voice.stopSpeaking();
    } catch (_) {
      /* Platform may be unavailable. */
    }
  }

  void _queueVoiceCleanup() {
    final cleanup = (_voiceCleanup ?? Future<void>.value()).then((_) => _cancelVoicePlatform());
    _voiceCleanup = cleanup;
    unawaited(cleanup.whenComplete(() {
      if (identical(_voiceCleanup, cleanup)) _voiceCleanup = null;
    }));
  }

  void _stopVoice({bool preserveAvatarCycle = false}) {
    _voiceResumeTimer?.cancel();
    final active = _listening || _speaking != null;
    if (!preserveAvatarCycle && _avatarVisible) _avatarEpoch++;
    if (!active && (preserveAvatarCycle || !_avatarContinuous)) return;
    _voiceEpoch++;
    setState(() {
      _listening = false;
      _listeningStarted = false;
      _speaking = null;
      _speechStarted = false;
      _speechCue = null;
      if (!preserveAvatarCycle) _avatarContinuous = false;
    });
    if (active) _queueVoiceCleanup();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _voiceForeground = true;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _voiceForeground = false;
      _stopVoice();
    }
  }

  Future<void> _toggleMicrophone() async {
    if (_listening) {
      _stopVoice();
      return;
    }
    if (_isLoading || _isLoadingMessages || _isCreatingConversation || _isPickingImage || !_voice.supported || !_voiceForeground) return;
    if (_avatarVisible && !_avatarAuthorized) return;
    final epoch = ++_voiceEpoch;
    final draft = _controller.text.trimRight();
    var heardSpeech = false;
    setState(() {
      _avatarError = null;
      _listening = true;
      _listeningStarted = false;
      _speaking = null;
      _speechStarted = false;
      _speechCue = null;
    });
    try {
      await _voiceCleanup;
      await _voice.stopSpeaking();
      if (!mounted || epoch != _voiceEpoch || (_avatarVisible && !_avatarAuthorized) || !_voiceForeground) return;
      await _voice.listen(
        onStarted: () {
          if (mounted && epoch == _voiceEpoch && _listening) setState(() => _listeningStarted = true);
        },
        onText: (text) {
          if (!mounted || epoch != _voiceEpoch || !_listening) return;
          if (!_listeningStarted) setState(() => _listeningStarted = true);
          final value = draft.isEmpty ? text : '$draft $text';
          heardSpeech = text.trim().isNotEmpty;
          _controller.value = TextEditingValue(
            text: value,
            selection: TextSelection.collapsed(offset: value.length),
          );
        },
        onDone: () {
          if (mounted && epoch == _voiceEpoch && _listening) {
            setState(() { _listening = false; _listeningStarted = false; });
            _queueVoiceCleanup();
            if (_avatarVisible && _avatarContinuous) {
              if (heardSpeech && _avatarAuthorized) {
                _sendAvatarQuestion();
              } else {
                _stopVoice();
                _showNotice('Aucune parole reconnue. Relancez la dictée.');
              }
            }
          }
        },
        onError: (message) {
          if (!mounted || epoch != _voiceEpoch) return;
          _stopVoice();
          _showNotice(message);
        },
      );
    } catch (_) {
      if (!mounted || epoch != _voiceEpoch) return;
      _stopVoice();
      _showNotice(
        'Microphone refusé, ou reconnaissance française indisponible.',
      );
    }
  }

  Future<void> _readMessage(ChatMessage message, {int? resumeAvatarEpoch}) async {
    if (_speaking == message) {
      _stopVoice();
      return;
    }
    if (!_voice.supported || message.isUser || message.isError || _isLoading || !_voiceForeground) return;
    if (_avatarVisible && (!_avatarAuthorized || !_messages.contains(message))) return;
    if (_speaking != null) return;
    _voiceResumeTimer?.cancel();
    final epoch = ++_voiceEpoch;
    final wasListening = _listening;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() {
      _avatarError = null;
      _speechRetryMessage = null;
      _listening = false;
      _listeningStarted = false;
      _speaking = message;
      _speechStarted = false;
      _speechCue = null;
      if (resumeAvatarEpoch == null) _avatarContinuous = false;
    });
    var completed = false;
    try {
      final cleanup = _voiceCleanup;
      if (cleanup != null) await cleanup;
      if (wasListening) await _voice.cancel();
      if (!mounted || epoch != _voiceEpoch || (_avatarVisible && !_avatarAuthorized) || !_voiceForeground) return;
      final result = await _voice.speak(message.text, onStarted: () {
        if (mounted && epoch == _voiceEpoch && _speaking == message) setState(() => _speechStarted = true);
      }, onCue: (cue) {
        if (mounted && epoch == _voiceEpoch && _speaking == message && _speechStarted &&
            _avatarVisible && _avatarAuthorized && _voiceForeground) {
          setState(() => _speechCue = cue);
        }
      });
      if (!mounted || epoch != _voiceEpoch) return;
      completed = result == VoicePlaybackResult.completed;
      if (!completed) {
        _stopVoice();
        if (result != VoicePlaybackResult.cancelled) {
          _reportPlaybackFailure(message, result);
        }
      }
    } catch (_) {
      if (mounted && epoch == _voiceEpoch) {
        _stopVoice();
        _reportPlaybackFailure(message, VoicePlaybackResult.failed);
      }
    } finally {
      if (mounted && epoch == _voiceEpoch) setState(() { _speaking = null; _speechStarted = false; _speechCue = null; });
    }
    if (completed && resumeAvatarEpoch != null && mounted && epoch == _voiceEpoch &&
        _avatarVisible && _avatarContinuous && _avatarAuthorized && resumeAvatarEpoch == _avatarEpoch) {
      _voiceResumeTimer = Timer(const Duration(milliseconds: 450), () {
        if (mounted && epoch == _voiceEpoch && resumeAvatarEpoch == _avatarEpoch && _avatarContinuous &&
            _avatarAuthorized && _voiceForeground && _controller.text.trim().isEmpty) {
          unawaited(_toggleMicrophone());
        }
      });
    }
  }

  void _reportPlaybackFailure(ChatMessage message, VoicePlaybackResult result) {
    _showNotice(switch (result) {
      VoicePlaybackResult.blocked => _avatarVisible
          ? 'Lecture automatique bloquée. Appuyez sur Lire la réponse maintenant.'
          : 'Lecture bloquée par le navigateur. Relancez la lecture depuis la réponse.',
      VoicePlaybackResult.unavailable => 'Aucune voix française disponible sur cet appareil.',
      VoicePlaybackResult.timedOut => 'La lecture vocale a dépassé le délai autorisé.',
      _ => 'La lecture vocale a échoué. Réessayez.',
    });
    if (_avatarVisible && _avatarAuthorized && _messages.contains(message)) {
      setState(() => _speechRetryMessage = message);
    }
  }

  Future<void> _sendMessage([String? suggestedQuestion]) async {
    if (suggestedQuestion != null && _selectedImage != null) {
      _showNotice('Envoyez ou retirez la pièce jointe avant d’utiliser une suggestion.');
      return;
    }
    await _submitQuestion(
      suggestedQuestion ?? _controller.text,
      attachment: _selectedImage,
    );
  }

  Future<void> _retryQuestion(
    String question,
    String? requestId, {
    SelectedChatImage? attachment,
    required bool agentic,
    bool? includeImages,
  }) async {
    await _submitQuestion(
      question,
      retry: true,
      retryRequestId: requestId,
      attachment: attachment,
      agentic: agentic,
      includeImages: includeImages,
    );
  }

  Future<void> _pickImage({
    ChatImageSource source = ChatImageSource.gallery,
  }) async {
    if (_isLoading || _isPickingImage || _isLoadingMessages || _isCreatingConversation) return;
    final token =
        widget.accessTokenProvider?.call() ??
        widget.supabaseClient?.auth.currentSession?.accessToken;
    if (_repository == null || token == null || token.isEmpty) {
      _showNotice('Connectez-vous pour joindre une image à une conversation.');
      return;
    }
    _stopVoice();
    final conversation = _activeConversationId;
    final userId = widget.supabaseClient?.auth.currentUser?.id;
    bool stillAuthorized() => mounted && _activeConversationId == conversation &&
        _accessToken?.isNotEmpty == true &&
        widget.supabaseClient?.auth.currentUser?.id == userId &&
        (userId != null || _accessToken == token);
    setState(() => _isPickingImage = true);
    try {
      final image = source == ChatImageSource.camera
          ? await (widget.cameraCapture?.call(context) ?? openLiveCamera(context,
              isAuthorized: stillAuthorized, sessionChanges: widget.supabaseClient?.auth.onAuthStateChange))
          : await _imagePicker.pickImage();
      if (!mounted || image == null) return;
      if (!stillAuthorized()) {
        return;
      }
      setState(() => _selectedImage = image);
    } on FormatException catch (error) {
      if (mounted) _showNotice(error.message);
    } on PlatformException catch (error) {
      if (mounted) {
        _showNotice(
          error.code.contains('denied') || error.code.contains('restricted')
              ? 'Accès à la caméra ou aux photos refusé. Vérifiez les autorisations.'
              : 'Appareil photo ou galerie indisponible. Réessayez.',
        );
      }
    } catch (_) {
      if (mounted) _showNotice('Impossible de sélectionner cette image.');
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  Future<void> _submitQuestion(
    String rawQuestion, {
    bool retry = false,
    String? retryRequestId,
    SelectedChatImage? attachment,
    bool? agentic,
    bool? includeImages,
    bool avatarTurn = false,
  }) async {
    if (_isLoading || _isPickingImage || _isLoadingMessages || _isCreatingConversation) return;
    if (avatarTurn && (!_avatarAuthorized || attachment != null || _selectedImage != null)) return;
    _stopVoice(preserveAvatarCycle: avatarTurn);
    final question = rawQuestion.trim();
    if (question.isEmpty) return;
    final requestId = retryRequestId ?? _newRequestId();
    final agentMode = agentic ?? _agentic;
    final imageMode = includeImages ?? _includeImages;
    final avatarEpoch = _avatarEpoch;
    final ownerId = widget.supabaseClient?.auth.currentUser?.id;
    final requestToken = _accessToken;
    var requestConversation = _activeConversationId;
    bool sameOwner() => mounted && (_repository == null ||
        (widget.supabaseClient?.auth.currentUser?.id == ownerId &&
        (ownerId != null ? _accessToken?.isNotEmpty == true : _accessToken == requestToken)));
    ChatMessage? freshAnswer;

    _controller.clear();
    setState(() {
      _avatarError = null;
      if (_repository != null && _activeConversationId == null) {
        _dashboardVisible = false;
        _transientChatVisible = true;
      }
      if (retry) {
        _messages.removeWhere(
          (message) =>
              message.isError &&
              message.retryQuestion == question &&
              message.retryRequestId == retryRequestId,
        );
      } else {
        _messages.add(
          ChatMessage(
            text: question,
            isUser: true,
            images: attachment == null
                ? const []
                : [
                    ChatImage(
                      url: '',
                      bytes: attachment.bytes,
                      mimeType: attachment.mimeType,
                    ),
                  ],
          ),
        );
        _selectedImage = null;
      }
      _isLoading = true;
      _loadingAgentic = agentMode;
    });
    _scrollToBottom();

    try {
      if (avatarTurn) await _voiceCleanup;
      if (!sameOwner() || _activeConversationId != requestConversation) return;
      if (_repository != null && _activeConversationId == null) {
        final conversation = await _repository.createConversation();
        if (!sameOwner() || _activeConversationId != requestConversation) return;
        requestConversation = conversation.id;
        setState(() => _activeConversationId = conversation.id);
      }
      final response = await _api.sendQuestion(
        question: question,
        history: _conversationMemory.messages,
        includeImages: imageMode,
        agentic: agentMode,
        conversationId: requestConversation,
        accessToken:
            widget.accessTokenProvider?.call() ??
            widget.supabaseClient?.auth.currentSession?.accessToken,
        requestId: requestId,
        attachment: attachment,
      );
      if (!sameOwner() || _activeConversationId != requestConversation) return;
      final answer = ChatMessage(text: response.answer, isUser: false, sources: response.sources, images: response.images, agent: response.agent);
      freshAnswer = answer;
      setState(() {
        _conversationMemory.recordExchange(question, response.answer);
        _messages.add(answer);
      });
      if (_repository != null) await _loadConversations();
    } on ChatRequestException catch (error) {
      if (!sameOwner() || _activeConversationId != requestConversation) return;
      _appendError(
        error.message,
        question,
        requestId,
        attachment,
        agentMode,
        imageMode,
      );
    } on ConversationRepositoryException catch (error) {
      if (!sameOwner() || _activeConversationId != requestConversation) return;
      _appendError(
        error.message,
        question,
        requestId,
        attachment,
        agentMode,
        imageMode,
      );
    } catch (_) {
      if (!sameOwner() || _activeConversationId != requestConversation) return;
      _appendError(
        'Une erreur inattendue est survenue. Réessayez.',
        question,
        requestId,
        attachment,
        agentMode,
        imageMode,
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
        _scrollToBottom();
      }
    }
    final answer = freshAnswer;
    if (avatarTurn && answer?.agent?.rateLimited == true && sameOwner() && _avatarVisible && avatarEpoch == _avatarEpoch) {
      _stopVoice();
      _showNotice('Limite Groq atteinte. Réessayez lorsque le service est disponible.');
      return;
    }
    if (avatarTurn && answer != null && sameOwner() && _activeConversationId == requestConversation &&
        _avatarVisible && _avatarAutoSpeak && avatarEpoch == _avatarEpoch && _voiceForeground && _avatarAuthorized) {
      unawaited(_readMessage(answer, resumeAvatarEpoch: avatarEpoch));
    } else if (avatarTurn && answer == null && mounted && _avatarVisible) {
      _stopVoice();
    }
  }

  void _appendError(
    String text,
    String question,
    String requestId,
    SelectedChatImage? attachment,
    bool agentic,
    bool includeImages,
  ) {
    if (!mounted) return;
    setState(() {
      _messages.add(
        ChatMessage(
          text: text,
          isUser: false,
          isError: true,
          retryQuestion: question,
          retryRequestId: requestId,
          retryImageBytes: attachment?.bytes,
          retryImageMimeType: attachment?.mimeType,
          retryAgentic: agentic,
          retryIncludeImages: includeImages,
        ),
      );
    });
  }

  String _newRequestId() {
    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  String? get _accessToken =>
      widget.accessTokenProvider?.call() ??
      widget.supabaseClient?.auth.currentSession?.accessToken;

  Future<void> _showApproval() async {
    final conversation = _activeConversationId;
    if (conversation == null || _isLoading) return;
    final requestId = _newRequestId();
    String token() {
      final value = _accessToken;
      if (value == null || value.isEmpty) {
        throw const ChatRequestException(
          'Votre session a expiré.',
          statusCode: 401,
        );
      }
      return value;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ApprovalDialog(
        propose: () => _api.proposeApproval(
          conversationId: conversation,
          accessToken: token(),
          requestId: requestId,
        ),
        decide: (review, approve) => _api.decideApproval(
          review: review,
          accessToken: token(),
          approve: approve,
        ),
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _changeTheme(bool dark) {
    widget.onThemeModeChanged?.call(dark ? ThemeMode.dark : ThemeMode.light);
  }

  Future<void> _showSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Paramètres',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mode sombre'),
                  secondary: const Icon(Icons.dark_mode_outlined),
                  value: _isDarkMode,
                  onChanged: (value) {
                    _changeTheme(value);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Recherche d’images'),
                  subtitle: const Text(
                    'Recherche facultative dans les images indexées.',
                  ),
                  secondary: const Icon(Icons.image_search_outlined),
                  value: _includeImages,
                  onChanged: (value) {
                    setState(() => _includeImages = value);
                    setSheetState(() {});
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  AppSidebar _buildSidebar({bool compact = false, VoidCallback? onClose}) =>
      AppSidebar(
        isCompact: compact,
        isDarkMode: _isDarkMode,
        onNewConversation: _resetConversation,
        onThemeChanged: _changeTheme,
        onSettings: _showSettings,
        onClose: onClose,
        profileEmail: widget.profileEmail,
        onProfile: widget.onProfile,
        conversations: _conversations,
        activeConversationId: _activeConversationId,
        destination: _repository == null || _activeConversationId != null || _transientChatVisible
            ? SidebarDestination.chat
            : _dashboardVisible
            ? SidebarDestination.dashboard
            : _favoritesOnly ? SidebarDestination.favorites : SidebarDestination.history,
        searchQuery: _searchQuery,
        searchController: _searchController,
        showArchived: _showArchived,
        favoritesOnly: _favoritesOnly,
        isLoadingConversations: _isLoadingConversations,
        hasMoreConversations: _hasMoreConversations,
        onDashboard: _repository == null ? null : _showDashboard,
        onHistory: _repository == null ? null : _showHistory,
        onFavorites: _repository == null ? null : _showFavorites,
        onCampusMap: _openCampusMap,
        onSearchChanged: _repository == null ? null : _onSearchChanged,
        onConnectivity: _openConnectivity,
        onVoiceAvatar: _repository == null ? null : _openVoiceAvatar,
        onArchivedChanged: _repository == null ? null : _setArchivedFilter,
        onOpenConversation: _repository == null ? null : _openConversation,
        onRenameConversation: _repository == null ? null : _renameConversation,
        onDeleteConversation: _repository == null ? null : _deleteConversation,
        onArchiveConversation: _repository == null ? null : _toggleArchive,
        onFavoriteConversation: _repository == null ? null : _toggleFavorite,
        onLoadMore: _loadMoreConversations,
      );

  void _openCampusMap() {
    _stopVoice();
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const CampusMapScreen()));
  }

  void _openConnectivity({bool nfcFirst = false}) {
    _stopVoice();
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => ConnectivityScreen(nfcFirst: nfcFirst)));
  }

  Future<void> _openDashboardCamera() async {
    if (_repository == null || _accessToken?.isNotEmpty != true) {
      _showNotice('Connectez-vous pour joindre une image à une conversation.');
      return;
    }
    if (_isLoading || _isPickingImage || _isCreatingConversation || _isLoadingMessages) return;
    setState(() {
      _dashboardVisible = false;
      _transientChatVisible = true;
    });
    await _pickImage(source: ChatImageSource.camera);
  }

  Object? get _displayName => widget.supabaseClient?.auth.currentUser?.userMetadata?['full_name'];

  void _openVoiceAvatar() {
    if (_repository == null || _accessToken?.isNotEmpty != true) {
      _showNotice('Connectez-vous pour utiliser l’assistant vocal.');
      return;
    }
    if (_isLoading || _isLoadingMessages || _isCreatingConversation || _isPickingImage) return;
    if (_selectedImage != null) {
      _showNotice('Envoyez ou retirez la pièce jointe avant de continuer avec la voix.');
      return;
    }
    _stopVoice();
    setState(() {
      _avatarVisible = true;
      _avatarEpoch++;
      _avatarContinuous = false;
      _avatarError = null;
    });
  }

  void _closeVoiceAvatar() {
    _stopVoice();
    setState(() => _avatarVisible = false);
  }

  void _sendAvatarQuestion() {
    if (!_avatarAuthorized) {
      _showNotice('Votre session a expiré.');
      return;
    }
    if (_selectedImage != null) {
      _showNotice('Retirez la pièce jointe avant une question vocale.');
      return;
    }
    unawaited(_submitQuestion(_controller.text, agentic: true, avatarTurn: true));
  }

  bool get _avatarAuthorized => _repository != null && _accessToken?.isNotEmpty == true;

  void _setAvatarAutoSpeak(bool enabled) {
    if (!enabled) _stopVoice();
    setState(() => _avatarAutoSpeak = enabled);
  }

  void _setAvatarContinuous(bool enabled) {
    if (!enabled) { _stopVoice(); return; }
    if (!_avatarAuthorized || !_voice.supported || !_voiceForeground || _isLoading) return;
    setState(() { _avatarContinuous = true; _avatarAutoSpeak = true; });
    if (!_listening && _speaking == null && _controller.text.trim().isEmpty) unawaited(_toggleMicrophone());
  }

  void _interruptAvatar() {
    _stopVoice();
    if (_isLoading) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Audio interrompu. La recherche en cours continue.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_avatarVisible) {
      final authenticated = _repository != null && _accessToken?.isNotEmpty == true;
      final latestError = _messages.isNotEmpty && _messages.last.isError ? _messages.last.text : null;
      final error = authenticated ? _avatarError ?? latestError : 'Votre session a expiré.';
      final phase = _isLoading ? VoiceAvatarPhase.thinking : _listeningStarted ? VoiceAvatarPhase.listening : _speechStarted ? VoiceAvatarPhase.speaking : error != null ? VoiceAvatarPhase.error : VoiceAvatarPhase.idle;
      return VoiceAvatarScreen(
        phase: phase,
        greeting: emsiGreeting(displayName: authenticated ? _displayName : null, email: authenticated ? widget.profileEmail : null),
        controller: _controller,
        messages: authenticated ? _messages : const [],
        voiceSupported: authenticated && _voice.supported,
        error: error,
        onRetryPlayback: authenticated && _voice.supported && _avatarError != null &&
                _speaking == null && !_isLoading && _messages.contains(_speechRetryMessage)
            ? () => _readMessage(_speechRetryMessage!)
            : null,
        audioStarting: (_listening && !_listeningStarted) || (_speaking != null && !_speechStarted),
        autoSpeak: _avatarAutoSpeak,
        continuous: _avatarContinuous,
        onAutoSpeakChanged: _setAvatarAutoSpeak,
        onContinuousChanged: _setAvatarContinuous,
        authenticated: authenticated,
        speaking: _speaking,
        speechCue: authenticated && _speechStarted ? _speechCue : null,
        onMicrophone: _toggleMicrophone,
        onStop: _interruptAvatar,
        onSend: _sendAvatarQuestion,
        onRead: _readMessage,
        onClose: _closeVoiceAvatar,
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1080;
    final tablet = width >= 720 && !desktop;
    final theme = Theme.of(context);
    return Scaffold(
      drawer: desktop || tablet
          ? null
          : Drawer(
              child: _buildSidebar(
                onClose: () => Navigator.of(context).maybePop(),
              ),
            ),
      appBar: AppBar(
        titleSpacing: desktop ? 24 : null,
        title: Row(
          children: [
            if (desktop) ...[
              const EmsiBrandMark(size: 36),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'EMSI-ChatBot',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Assistant documentaire de la brochure EMSI',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (width < 480)
            PopupMenuButton<String>(
              key: const ValueKey('mobile-account-menu'),
              tooltip: 'Compte et paramètres',
              onSelected: (value) {
                if (value == 'profile') widget.onProfile?.call();
                if (value == 'settings') _showSettings();
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'profile',
                  enabled: widget.onProfile != null,
                  child: const Text('Profil'),
                ),
                const PopupMenuItem(
                  value: 'settings',
                  child: Text('Paramètres'),
                ),
              ],
              icon: const Icon(Icons.more_vert_rounded),
            )
          else ...[
            IconButton(
              tooltip: 'Profil',
              onPressed: widget.onProfile,
              icon: const Icon(Icons.account_circle_outlined),
            ),
            IconButton(
              tooltip: 'Paramètres',
              onPressed: _showSettings,
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
          IconButton(
            key: const ValueKey('appbar-new-conversation'),
            tooltip: 'Nouvelle conversation',
            onPressed: _isLoading ? null : _resetConversation,
            icon: const Icon(Icons.edit_square),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          if (desktop)
            _buildSidebar()
          else if (tablet)
            _buildSidebar(compact: true),
          Expanded(child: _buildWorkspace()),
        ],
      ),
    );
  }

  Widget _buildWorkspace() {
    if (_repository != null && _activeConversationId == null) {
      if (_isLoadingMessages) {
        return const Center(child: CircularProgressIndicator());
      }
      if (_dashboardVisible) {
        return PersonalDashboard(
          email: widget.profileEmail,
          displayName: _displayName,
          stats: _dashboardStats,
          recentConversations: _conversations
              .where((conversation) => !conversation.isArchived)
              .take(5)
              .toList(growable: false),
          isLoading: _isLoadingConversations || _isCreatingConversation,
          errorMessage: _conversationsError,
          onNewConversation: _createConversation,
          onOpenConversation: _openConversation,
          onHistory: _showHistory,
          onRetry: () => _loadConversations(),
          onVoiceAvatar: _openVoiceAvatar,
          onCampusMap: _openCampusMap,
          onConnectivity: _openConnectivity,
          onNfc: () => _openConnectivity(nfcFirst: true),
          onCamera: _openDashboardCamera,
        );
      }
      if (!_transientChatVisible) return _buildHistoryWorkspace();
    }
    if (_isLoadingMessages) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      key: const ValueKey(_screenKey),
      children: [
        if (_repository != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('Classique'),
                  selected: !_agentic,
                  onSelected: _isLoading
                      ? null
                      : (_) => setState(() => _agentic = false),
                ),
                ChoiceChip(
                  label: const Text('Agentique'),
                  selected: _agentic,
                  onSelected: _isLoading
                      ? null
                      : (_) => setState(() => _agentic = true),
                ),
                if (_agentic && _activeConversationId != null)
                  TextButton.icon(
                    onPressed: _isLoading ? null : _showApproval,
                    icon: const Icon(Icons.verified_user_outlined),
                    label: const Text('Tester une approbation'),
                  ),
              ],
            ),
          ),
        Expanded(
          child: _messages.isEmpty
              ? SingleChildScrollView(
                  child: WelcomePanel(onSuggestion: _sendMessage),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 24,
                  ),
                  itemCount: _messages.length + (_isLoading ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _messages.length) {
                      return _LoadingMessage(agentic: _loadingAgentic);
                    }
                    final message = _messages[index];
                    return Center(
                      key: ValueKey(
                        'chat-message-${message.isUser ? 'user' : 'assistant'}-$index',
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: ChatMessageBubble(
                          message: message,
                          speaking: _speaking == message,
                          onRead:
                              _repository != null &&
                                  _voice.supported &&
                                  !message.isUser &&
                                  !message.isError
                              ? () => _readMessage(message)
                              : null,
                          onRetry: message.retryQuestion == null
                              ? null
                              : () => _retryQuestion(
                                  message.retryQuestion!,
                                  message.retryRequestId,
                                  agentic: message.retryAgentic,
                                  includeImages: message.retryIncludeImages,
                                  attachment: message.retryImageBytes == null
                                      ? null
                                      : SelectedChatImage(
                                          bytes: message.retryImageBytes!,
                                          mimeType:
                                              message.retryImageMimeType ??
                                              'image/jpeg',
                                          fileName: 'image',
                                        ),
                                ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        ChatComposer(
          controller: _controller,
          agentic: _agentic,
          isLoading: _isLoading,
          isPickingImage: _isPickingImage,
          includeImages: _includeImages,
          onIncludeImagesChanged: (value) =>
              setState(() => _includeImages = value),
          onSend: _sendMessage,
          showVoice: _repository != null,
          listening: _listening,
          onMicrophone: _voice.supported ? _toggleMicrophone : null,
          onManualEdit: (_) {
            if (_listening) _stopVoice();
          },
          selectedImage: _selectedImage,
          onPickImage: () => _pickImage(),
          showCamera: _repository != null,
          onCaptureImage: _repository == null ? null : () => _pickImage(source: ChatImageSource.camera),
          onRemoveImage: () => setState(() => _selectedImage = null),
        ),
      ],
    );
  }

  Widget _buildHistoryWorkspace() {
    final title = _favoritesOnly
        ? 'Conversations favorites'
        : _showArchived
        ? 'Conversations archivées'
        : 'Historique des conversations';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.contentWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 14),
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            if (_conversationsError != null)
              ListTile(
                leading: const Icon(Icons.error_outline),
                title: Text(_conversationsError!),
                trailing: TextButton(
                  onPressed: () => _loadConversations(),
                  child: const Text('Réessayer'),
                ),
              ),
            if (_isLoadingConversations && _conversations.isEmpty)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_conversations.isEmpty)
              const Expanded(
                child: Center(child: Text('Aucune conversation à afficher.')),
              )
            else
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  itemCount:
                      _conversations.length + (_hasMoreConversations ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _conversations.length) {
                      return Center(
                        child: TextButton(
                          onPressed: _loadMoreConversations,
                          child: const Text('Charger plus'),
                        ),
                      );
                    }
                    final conversation = _conversations[index];
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          conversation.isFavorite
                              ? Icons.star_rounded
                              : Icons.chat_outlined,
                        ),
                        title: Text(conversation.title),
                        subtitle: Text(
                          conversation.lastMessage ?? 'Aucun message',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text('${conversation.messageCount} messages'),
                        onTap: () => _openConversation(conversation),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RenameConversationDialog extends StatefulWidget {
  const _RenameConversationDialog({required this.initialTitle});

  final String initialTitle;

  @override
  State<_RenameConversationDialog> createState() =>
      _RenameConversationDialogState();
}

class _RenameConversationDialogState extends State<_RenameConversationDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Renommer la conversation'),
    content: TextField(
      key: const ValueKey('rename-title-field'),
      controller: _controller,
      autofocus: true,
      maxLength: 120,
      decoration: const InputDecoration(labelText: 'Titre'),
      onSubmitted: (value) => Navigator.of(context).pop(value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_controller.text),
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

class _LoadingMessage extends StatelessWidget {
  const _LoadingMessage({required this.agentic});
  final bool agentic;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.primary,
                  semanticsLabel: 'Recherche dans la brochure en cours',
                ),
              ),
              const SizedBox(width: 12),
              Text(
                agentic
                    ? 'Requête agentique en cours…'
                    : 'Recherche dans la brochure EMSI…',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
