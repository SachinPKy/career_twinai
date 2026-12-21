import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Multi-Model AI Service with Automatic Key Rotation & Multi-Tier Failover
class AiModelService {
  // Configured Key Lists for each AI model provider
  static List<String> geminiApiKeys = [];
  static List<String> nvidiaApiKeys = [];
  static List<String> groqApiKeys = [];
  static List<String> grokApiKeys = [];
  static List<String> openAiApiKeys = [];
  static List<String> openRouterApiKeys = [];

  static bool _hasLoadedKeys = false;

  /// Load keys from local storage on app start
  static Future<void> loadKeysFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Load default keys from SharedPreferences or environment
      geminiApiKeys = prefs.getStringList('gemini_api_keys') ?? [];
      nvidiaApiKeys = prefs.getStringList('nvidia_api_keys') ?? [];
      groqApiKeys = prefs.getStringList('groq_api_keys') ?? [];
      grokApiKeys = prefs.getStringList('grok_api_keys') ?? [];
      openAiApiKeys = prefs.getStringList('openai_api_keys') ?? [];
      openRouterApiKeys = prefs.getStringList('openrouter_api_keys') ?? [];

      _hasLoadedKeys = true;
    } catch (e) {
      debugPrint('Error loading API keys from storage');
    }
  }

  /// Save keys to local storage
  static Future<void> saveKeysToStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('gemini_api_keys', geminiApiKeys);
      await prefs.setStringList('nvidia_api_keys', nvidiaApiKeys);
      await prefs.setStringList('groq_api_keys', groqApiKeys);
      await prefs.setStringList('grok_api_keys', grokApiKeys);
      await prefs.setStringList('openai_api_keys', openAiApiKeys);
      await prefs.setStringList('openrouter_api_keys', openRouterApiKeys);
    } catch (e) {
      debugPrint('Error saving API keys to storage');
    }
  }

  // Helper getters/setters for legacy single key calls
  static String get geminiApiKey =>
      geminiApiKeys.isNotEmpty ? geminiApiKeys.first : "";
  static set geminiApiKey(String key) {
    if (key.trim().isNotEmpty && !geminiApiKeys.contains(key.trim())) {
      geminiApiKeys.insert(0, key.trim());
      saveKeysToStorage();
    }
  }

  static String get nvidiaApiKey =>
      nvidiaApiKeys.isNotEmpty ? nvidiaApiKeys.first : "";
  static set nvidiaApiKey(String key) {
    if (key.trim().isNotEmpty && !nvidiaApiKeys.contains(key.trim())) {
      nvidiaApiKeys.insert(0, key.trim());
      saveKeysToStorage();
    }
  }

  static String get groqApiKey =>
      groqApiKeys.isNotEmpty ? groqApiKeys.first : "";
  static set groqApiKey(String key) {
    if (key.trim().isNotEmpty && !groqApiKeys.contains(key.trim())) {
      groqApiKeys.insert(0, key.trim());
      saveKeysToStorage();
    }
  }

  static String get openAiApiKey =>
      openAiApiKeys.isNotEmpty ? openAiApiKeys.first : "";
  static set openAiApiKey(String key) {
    if (key.trim().isNotEmpty && !openAiApiKeys.contains(key.trim())) {
      openAiApiKeys.insert(0, key.trim());
      saveKeysToStorage();
    }
  }

  static String get openRouterApiKey =>
      openRouterApiKeys.isNotEmpty ? openRouterApiKeys.first : "";
  static set openRouterApiKey(String key) {
    if (key.trim().isNotEmpty && !openRouterApiKeys.contains(key.trim())) {
      openRouterApiKeys.insert(0, key.trim());
      saveKeysToStorage();
    }
  }

  /// Add a key to a specific provider
  static void addKey(String provider, String key) {
    final cleanKey = key.trim();
    if (cleanKey.isEmpty) return;
    switch (provider.toLowerCase()) {
      case 'gemini':
        if (!geminiApiKeys.contains(cleanKey)) geminiApiKeys.add(cleanKey);
        break;
      case 'nvidia':
        if (!nvidiaApiKeys.contains(cleanKey)) nvidiaApiKeys.add(cleanKey);
        break;
      case 'groq':
        if (!groqApiKeys.contains(cleanKey)) groqApiKeys.add(cleanKey);
        break;
      case 'grok':
        if (!grokApiKeys.contains(cleanKey)) grokApiKeys.add(cleanKey);
        break;
      case 'openai':
        if (!openAiApiKeys.contains(cleanKey)) openAiApiKeys.add(cleanKey);
        break;
      case 'openrouter':
        if (!openRouterApiKeys.contains(cleanKey))
          openRouterApiKeys.add(cleanKey);
        break;
    }
    saveKeysToStorage();
  }

  /// Generate AI response with key rotation failover:
  /// Rotates through Gemini, NVIDIA, Grok, Groq, OpenAI, and OpenRouter providers.
  Future<String> generateResponse(String prompt) async {
    if (!_hasLoadedKeys) {
      await loadKeysFromStorage();
    }

    // Tier 1: Gemini Keys Cascade
    for (int i = 0; i < geminiApiKeys.length; i++) {
      final key = geminiApiKeys[i].trim();
      if (key.isEmpty) continue;
      try {
        final reply = await _callGeminiWithKey(prompt, key);
        debugPrint(
            'Successfully generated AI response using Gemini Key #${i + 1}');
        return reply;
      } catch (e) {
        debugPrint(
            "Gemini Key #${i + 1} exhausted/failed. Rotating to next key...");
      }
    }

    // Tier 2: NVIDIA Nemotron Keys Cascade (nvidia/nemotron-3.5-lightning-30b-a3b)
    for (int i = 0; i < nvidiaApiKeys.length; i++) {
      final key = nvidiaApiKeys[i].trim();
      if (key.isEmpty) continue;
      try {
        final reply = await _callNvidiaWithKey(prompt, key);
        debugPrint(
            'Successfully generated AI response using NVIDIA Nemotron Key #${i + 1}');
        return reply;
      } catch (e) {
        debugPrint(
            "NVIDIA Key #${i + 1} exhausted/failed. Rotating to next key...");
      }
    }

    // Tier 3: xAI Grok Keys
    for (int i = 0; i < grokApiKeys.length; i++) {
      final key = grokApiKeys[i].trim();
      if (key.isEmpty) continue;
      try {
        final reply = await _callGrokWithKey(prompt, key);
        debugPrint(
            'Successfully generated AI response using Grok Key #${i + 1}');
        return reply;
      } catch (e) {
        debugPrint('Grok Key #${i + 1} failed. Rotating to next key...');
      }
    }

    // Tier 3: Groq Keys Cascade
    for (int i = 0; i < groqApiKeys.length; i++) {
      final key = groqApiKeys[i].trim();
      if (key.isEmpty) continue;
      try {
        final reply = await _callGroqWithKey(prompt, key);
        debugPrint(
            'Successfully generated AI response using Groq Key #${i + 1}');
        return reply;
      } catch (e) {
        debugPrint(
            "Groq Key #${i + 1} exhausted/failed. Rotating to next key...");
      }
    }

    // Tier 4: OpenAI Keys Cascade (GPT-4o-mini)
    for (int i = 0; i < openAiApiKeys.length; i++) {
      final key = openAiApiKeys[i].trim();
      if (key.isEmpty) continue;
      try {
        final reply = await _callOpenAiWithKey(prompt, key);
        debugPrint(
            'Successfully generated AI response using OpenAI Key #${i + 1}');
        return reply;
      } catch (e) {
        debugPrint(
            "OpenAI Key #${i + 1} exhausted/failed. Rotating to next key...");
      }
    }

    // Tier 5: OpenRouter Keys Cascade
    for (int i = 0; i < openRouterApiKeys.length; i++) {
      final key = openRouterApiKeys[i].trim();
      if (key.isEmpty) continue;
      try {
        final reply = await _callOpenRouterWithKey(prompt, key);
        debugPrint(
            'Successfully generated AI response using OpenRouter Key #${i + 1}');
        return reply;
      } catch (e) {
        debugPrint("OpenRouter Key #${i + 1} exhausted/failed. Rotating...");
      }
    }

    // Each caller can build an honest local answer from its own inputs.
    return '';
  }

  /// 1. Google Gemini Single Key API Call (Cascade models: gemini-2.5-flash, gemini-2.0-flash)
  Future<String> _callGeminiWithKey(String prompt, String apiKey) async {
    final models = [
      'gemini-2.5-flash',
      'gemini-2.0-flash',
      'gemini-1.5-flash-latest'
    ];
    for (final m in models) {
      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent?key=$apiKey',
      );
      try {
        final response = await http
            .post(
              url,
              headers: {
                'Content-Type': 'application/json',
                'User-Agent': 'Mozilla/5.0'
              },
              body: jsonEncode({
                'contents': [
                  {
                    'parts': [
                      {
                        'text':
                            'You are CareerTwin AI Advisor. Be encouraging, concise, and helpful for academic & placement queries.\nUser query: $prompt'
                      }
                    ]
                  }
                ]
              }),
            )
            .timeout(const Duration(seconds: 30));

        if (response.statusCode == 200) {
          final data = jsonDecode(utf8.decode(response.bodyBytes));
          final text =
              data['candidates']?[0]?['content']?['parts']?[0]?['text'];
          if (text != null && text.toString().trim().isNotEmpty) {
            return text.toString().trim();
          }
        }
      } catch (e) {
        debugPrint('Gemini model $m call error');
      }
    }
    throw Exception('All Gemini model endpoints failed/exhausted.');
  }

  /// 2. NVIDIA NIM API Call (Cascade models: meta/muse-glimmer-30b, nvidia/nemotron-3.5-lightning-30b-a3b)
  Future<String> _callNvidiaWithKey(String prompt, String apiKey) async {
    final models = [
      'meta/muse-glimmer-30b',
      'nvidia/nemotron-3.5-lightning-30b-a3b'
    ];
    final url =
        Uri.parse('https://integrate.api.nvidia.com/v1/chat/completions');

    for (final m in models) {
      try {
        final response = await http
            .post(
              url,
              headers: {
                'Authorization': 'Bearer $apiKey',
                'Content-Type': 'application/json',
                'User-Agent': 'Mozilla/5.0',
              },
              body: jsonEncode({
                'model': m,
                'messages': [
                  {
                    'role': 'system',
                    'content':
                        'You are CareerTwin AI Advisor. Be encouraging, concise, and helpful for academic & placement queries.'
                  },
                  {'role': 'user', 'content': prompt}
                ],
                'temperature': 0.7,
                'max_tokens': 1024,
              }),
            )
            .timeout(const Duration(seconds: 25));

        if (response.statusCode == 200) {
          final data = jsonDecode(utf8.decode(response.bodyBytes));
          final message = data['choices']?[0]?['message'];
          if (message != null) {
            final content = message['content']?.toString().trim() ?? '';
            if (content.isNotEmpty) return content;
          }
        } else {
          debugPrint(
              'NVIDIA API model $m returned HTTP ${response.statusCode}');
        }
      } catch (e) {
        debugPrint('NVIDIA NIM API model $m call error');
      }
    }
    throw Exception('NVIDIA NIM model endpoints failed or exhausted.');
  }

  /// 2. Groq Cloud API Call (Cascade models: openai/gpt-oss-20b, llama-3.1-8b-instant, qwen/qwen3.6-27b)
  Future<String> _callGroqWithKey(String prompt, String apiKey) async {
    final models = [
      'openai/gpt-oss-20b',
      'llama-3.1-8b-instant',
      'qwen/qwen3.6-27b',
      'llama-3.3-70b-versatile'
    ];
    for (final m in models) {
      final url = Uri.parse('https://api.groq.com/openai/v1/chat/completions');
      try {
        final response = await http
            .post(
              url,
              headers: {
                'Authorization': 'Bearer $apiKey',
                'Content-Type': 'application/json',
                'User-Agent': 'Mozilla/5.0'
              },
              body: jsonEncode({
                'model': m,
                'messages': [
                  {
                    'role': 'system',
                    'content': 'You are CareerTwin AI Advisor.'
                  },
                  {'role': 'user', 'content': prompt}
                ],
                'temperature': 0.7,
              }),
            )
            .timeout(const Duration(seconds: 30));

        if (response.statusCode == 200) {
          final data = jsonDecode(utf8.decode(response.bodyBytes));
          final text = data['choices']?[0]?['message']?['content'];
          if (text != null && text.toString().trim().isNotEmpty) {
            return text.toString().trim();
          }
        }
      } catch (e) {
        debugPrint('Groq model $m call error');
      }
    }
    throw Exception('All Groq model endpoints failed/exhausted.');
  }

  /// xAI Grok OpenAI-compatible chat completion endpoint.
  Future<String> _callGrokWithKey(String prompt, String apiKey) async {
    final response = await http
        .post(
          Uri.parse('https://api.x.ai/v1/chat/completions'),
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json'
          },
          body: jsonEncode({
            'model': 'grok-4.7',
            'messages': [
              {
                'role': 'system',
                'content':
                    'You are CareerTwin AI Advisor. Be accurate, encouraging, and format answers with clear Markdown headings and action lists.'
              },
              {'role': 'user', 'content': prompt},
            ],
            'temperature': 0.5,
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final content = data['choices']?[0]?['message']?['content'];
      if (content != null && content.toString().trim().isNotEmpty)
        return content.toString().trim();
    }
    throw Exception('Grok HTTP ${response.statusCode}');
  }

  /// 3. OpenAI GPT-4o-mini API Call
  Future<String> _callOpenAiWithKey(String prompt, String apiKey) async {
    final url = Uri.parse('https://api.openai.com/v1/chat/completions');
    final response = await http
        .post(
          url,
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': 'gpt-4o-mini',
            'messages': [
              {'role': 'system', 'content': 'You are CareerTwin AI Advisor.'},
              {'role': 'user', 'content': prompt}
            ],
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return data['choices'][0]['message']['content'];
    }
    throw Exception('OpenAI HTTP ${response.statusCode}');
  }

  /// 4. OpenRouter Free Models Call
  Future<String> _callOpenRouterWithKey(String prompt, String apiKey) async {
    final url = Uri.parse('https://openrouter.ai/api/v1/chat/completions');
    final response = await http
        .post(
          url,
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': 'nvidia/nemotron-3.5-lightning:free',
            'messages': [
              {'role': 'system', 'content': 'You are CareerTwin AI Advisor.'},
              {'role': 'user', 'content': prompt}
            ],
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return data['choices'][0]['message']['content'];
    }
    throw Exception('OpenRouter HTTP ${response.statusCode}');
  }
}
