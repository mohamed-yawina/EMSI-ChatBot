import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/chat_models.dart';
import 'image_selection_service.dart';

class ChatRequestException implements Exception {
  final String message;
  final int? statusCode;
  const ChatRequestException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ChatApiService {
  ChatApiService({http.Client? client, String? baseUrl})
    : _baseUrl = _normalizeBaseUrl(baseUrl ?? _configuredBaseUrl),
      _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final String _baseUrl;

  static const String _configuredBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
  );

  static bool get requiresHttpsConfiguration =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android && kReleaseMode;

  static bool isHttpsBaseUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty &&
      uri.userInfo.isEmpty && !uri.hasQuery && !uri.hasFragment;
  }

  static bool get releaseConfigurationValid => !requiresHttpsConfiguration || isHttpsBaseUrl(_configuredBaseUrl);

  static String get defaultBaseUrl {
    if (kIsWeb) return 'http://127.0.0.1:8000';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  String get baseUrl => _baseUrl;

  static String _normalizeBaseUrl(String value) {
    // Dart-owned sockets do not necessarily enforce Android's native network
    // policy. Reject insecure or unset production endpoints before requests.
    if (requiresHttpsConfiguration && !isHttpsBaseUrl(value)) {
      throw const ChatRequestException('Une adresse API HTTPS est requise pour la version Android de production.');
    }
    final chosen = value.trim().isEmpty ? defaultBaseUrl : value.trim();
    return chosen.endsWith('/')
        ? chosen.substring(0, chosen.length - 1)
        : chosen;
  }

  Future<ChatResponse> sendQuestion({
    required String question,
    required List<Map<String, String>> history,
    required bool includeImages,
    String? conversationId,
    String? accessToken,
    String? requestId,
    SelectedChatImage? attachment,
    bool agentic = false,
  }) async {
    final persistent = conversationId != null;
    if (agentic && !persistent) {
      throw const ChatRequestException(
        'Connectez-vous pour utiliser le mode agentique.',
      );
    }
    if (persistent &&
        (accessToken == null || accessToken.isEmpty || requestId == null)) {
      throw const ChatRequestException(
        'Votre session a expiré. Reconnectez-vous pour continuer.',
      );
    }
    if (attachment != null && !persistent) {
      throw const ChatRequestException(
        'Connectez-vous pour envoyer une image au chatbot.',
      );
    }
    final payload = <String, dynamic>{
      'question': question,
      'use_llm': true,
      'include_images': includeImages,
    };
    if (persistent) {
      payload['request_id'] = requestId;
      if (agentic) payload['mode'] = 'agentic';
    } else {
      payload['history'] = history;
    }
    final endpoint = persistent
        ? '$_baseUrl/api/conversations/$conversationId/${attachment == null ? 'chat' : 'vision'}'
        : '$_baseUrl/api/chat';
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      if (persistent) 'Authorization': 'Bearer $accessToken',
    };
    late final http.Response response;
    try {
      if (attachment == null) {
        response = await _client
            .post(
              Uri.parse(endpoint),
              headers: headers,
              body: jsonEncode(payload),
            )
            .timeout(Duration(seconds: agentic ? 330 : 240));
      } else {
        final multipart = http.MultipartRequest('POST', Uri.parse(endpoint))
          ..headers['Authorization'] = 'Bearer $accessToken'
          ..fields['question'] = question
          ..fields['request_id'] = requestId!;
        if (agentic) multipart.fields['mode'] = 'agentic';
        multipart.files.add(
          http.MultipartFile.fromBytes(
            'image',
            attachment.bytes,
            filename: 'upload',
          ),
        );
        final streamed = await _client
            .send(multipart)
            .timeout(Duration(seconds: agentic ? 330 : 90));
        response = await http.Response.fromStream(streamed)
            .timeout(const Duration(seconds: 30));
      }
    } on TimeoutException {
      throw const ChatRequestException(
        'La réponse prend trop de temps. Vérifiez que FastAPI fonctionne puis réessayez.',
      );
    } on http.ClientException {
      throw const ChatRequestException(
        'Connexion au serveur impossible. Vérifiez l’adresse FastAPI et réessayez.',
      );
    }

    if (response.statusCode != 200) {
      throw ChatRequestException(
        _messageForResponse(response),
        statusCode: response.statusCode,
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ChatRequestException(
        'Le serveur a retourné une réponse illisible. Réessayez dans un instant.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ChatRequestException(
        'Le serveur a retourné une réponse inattendue.',
      );
    }

    final rawSources = decoded['sources'];
    final sources = <ChatSource>[];
    final seenSources = <String>{};
    if (rawSources is List) {
      for (final raw in rawSources.whereType<Map<String, dynamic>>()) {
        final source = ChatSource.fromJson(raw);
        if (seenSources.add(source.identity)) sources.add(source);
      }
    }

    final images = <ChatImage>[];
    final rawImages = decoded['images'];
    if (rawImages is List) {
      for (final item in rawImages) {
        final image = ChatImage.fromJson(item, baseUrl: _baseUrl);
        final resolved = image.url;
        if (resolved.isNotEmpty &&
            !images.any((saved) => saved.url == resolved)) {
          images.add(image);
        }
      }
    }

    return ChatResponse(
      answer: (decoded['answer'] ?? 'Aucune réponse disponible.').toString(),
      sources: sources,
      images: images,
      agent: AgentRun.fromJson(decoded['agent']),
    );
  }

  Future<ApprovalReview> proposeApproval({
    required String conversationId,
    required String accessToken,
    required String requestId,
  }) => _approvalRequest(
    '$_baseUrl/api/conversations/$conversationId/approvals',
    accessToken,
    {
      'request_id': requestId,
      'action': {
        'name': 'simulate_sensitive_action',
        'description': 'Simuler une action sensible sans effet externe.',
      },
    },
    conversationId,
    requestId,
  );

  Future<ApprovalReview> decideApproval({
    required ApprovalReview review,
    required String accessToken,
    required bool approve,
  }) => _approvalRequest(
    '$_baseUrl/api/conversations/${review.conversationId}/approvals/${review.id}/decision',
    accessToken,
    {
      'request_id': review.requestId,
      'action': review.action,
      'decision': approve ? 'approved' : 'rejected',
    },
    review.conversationId,
    review.requestId,
    expectedId: review.id,
  );

  Future<ApprovalReview> _approvalRequest(
    String endpoint,
    String token,
    Map<String, dynamic> payload,
    String conversationId,
    String requestId, {
    String? expectedId,
  }) async {
    if (token.isEmpty) {
      throw const ChatRequestException(
        'Votre session a expiré.',
        statusCode: 401,
      );
    }
    try {
      final response = await _client
          .post(
            Uri.parse(endpoint),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json; charset=utf-8',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw ChatRequestException(
          _messageForResponse(response),
          statusCode: response.statusCode,
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      final review = ApprovalReview.fromJson(decoded);
      if (review.conversationId != conversationId ||
          review.requestId != requestId ||
          (expectedId != null && review.id != expectedId) ||
          review.description != (payload['action'] as Map)['description']) {
        throw const FormatException();
      }
      return review;
    } on TimeoutException {
      throw const ChatRequestException(
        'Délai dépassé. Résultat de la décision inconnu.',
      );
    } on http.ClientException {
      throw const ChatRequestException('Connexion au serveur impossible.');
    } on FormatException {
      throw const ChatRequestException('Réponse d’approbation invalide.');
    }
  }

  String _messageForResponse(http.Response response) {
    if (response.statusCode == 503) {
      try {
        final body = jsonDecode(utf8.decode(response.bodyBytes));
        if (body is Map &&
            body['detail'] is Map &&
            body['detail']['code'] == 'agentic_disabled') {
          return 'Le mode agentique est désactivé. Utilisez le mode classique.';
        }
      } on FormatException {
        // Fall back to the ordinary service error for non-JSON responses.
      }
    }
    return _messageForStatus(response.statusCode);
  }

  String _messageForStatus(int statusCode) => switch (statusCode) {
    401 => 'Votre session a expiré. Reconnectez-vous puis réessayez.',
    403 ||
    404 => 'Cette conversation n’est plus accessible. Actualisez l’historique.',
    422 =>
      'La question ne peut pas être traitée. Reformulez-la puis réessayez.',
    413 => 'L\u2019image d\u00e9passe la limite de 5 Mo.',
    415 => 'Utilisez une image JPEG, PNG ou WebP.',
    409 => 'Cette demande est déjà traitée, expirée ou indisponible.',
    429 => 'La limite Groq est atteinte. Réessayez dans quelques instants.',
    503 =>
      'Le service est occupé pour le moment. Réessayez dans quelques instants.',
    500 || 502 =>
      'Le serveur a rencontré un problème. Réessayez dans quelques instants.',
    504 =>
      'Le serveur met trop de temps à répondre. Réessayez dans un instant.',
    _ => 'Le serveur est temporairement indisponible (erreur $statusCode).',
  };

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
