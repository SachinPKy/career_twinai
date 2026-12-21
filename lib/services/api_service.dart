import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:http/http.dart' as http;

class ApiService {
  static Future<Map<String, String>> authHeaders() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) throw StateError('Please sign in again.');
    return {'Authorization': 'Bearer $token'};
  }

  // Automatically choose proper host IP depending on platform (Android emulator vs Desktop/Web)
  static String get baseUrl {
    const deploymentUrl = String.fromEnvironment('API_BASE_URL');
    if (deploymentUrl.trim().isNotEmpty) {
      return deploymentUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    }
    if (kIsWeb) {
      if ((Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1') &&
          Uri.base.port != 8000) return 'http://localhost:8000/api';
      return '${Uri.base.origin}/api';
    }
    try {
      if (Platform.isAndroid) {
        return 'http://10.0.2.2:8000/api';
      }
    } catch (_) {}
    return 'http://localhost:8000/api';
  }

  /// Health check
  Future<Map<String, dynamic>?> getHealth() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService getHealth error: $e');
    }
    return null;
  }

  /// Operational provider, retrieval, and model diagnostics (contains no secrets).
  Future<Map<String, dynamic>?> getSystemStatus() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/system/status'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) return jsonDecode(utf8.decode(res.bodyBytes));
    } catch (e) {
      debugPrint('ApiService getSystemStatus error: $e');
    }
    return null;
  }

  /// Get student digital twin
  Future<Map<String, dynamic>?> getDigitalTwin(String studentId) async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/students/$studentId/digital-twin'),
              headers: await authHeaders())
          .timeout(const Duration(seconds: 3));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService getDigitalTwin error: $e');
    }
    return null;
  }

  /// Get student recommendations
  Future<Map<String, dynamic>?> getRecommendations(String studentId) async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/students/$studentId/recommendations'),
              headers: await authHeaders())
          .timeout(const Duration(seconds: 3));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService getRecommendations error: $e');
    }
    return null;
  }

  /// Add new activity to student
  Future<Map<String, dynamic>?> addActivity(
      String studentId, Map<String, dynamic> activityData) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/students/$studentId/activities'),
            headers: {
              ...await authHeaders(),
              'Content-Type': 'application/json'
            },
            body: jsonEncode(activityData),
          )
          .timeout(const Duration(seconds: 3));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService addActivity error: $e');
    }
    return null;
  }

  /// Predict career for student
  Future<Map<String, dynamic>?> predictCareer(String studentId) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/predict-career'),
            headers: {
              ...await authHeaders(),
              'Content-Type': 'application/json'
            },
            body: jsonEncode({'student_id': studentId}),
          )
          .timeout(const Duration(seconds: 3));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService predictCareer error: $e');
    }
    return null;
  }

  /// Get opportunities
  Future<List<dynamic>> getOpportunities({String? type}) async {
    try {
      final uri = type != null && type.isNotEmpty
          ? Uri.parse('$baseUrl/opportunities?type=$type')
          : Uri.parse('$baseUrl/opportunities');
      final res = await http
          .get(uri, headers: await authHeaders())
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService getOpportunities error: $e');
    }
    return [];
  }

  /// Get ML Evaluation & Algorithm Benchmarks
  Future<Map<String, dynamic>?> getMLEvaluations() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/ml/evaluation'),
              headers: await authHeaders())
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService getMLEvaluations error: $e');
    }
    return null;
  }

  /// Get RAG A/B Benchmarks & Ablation Studies
  Future<Map<String, dynamic>?> getRAGEvaluations() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/ml/rag-evaluation'),
              headers: await authHeaders())
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService getRAGEvaluations error: $e');
    }
    return null;
  }

  /// Get Explainable AI (XAI) Career Prediction
  Future<Map<String, dynamic>?> getCareerPredictionXAI(String studentId) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/ml/career-predict-explain'),
            headers: {
              ...await authHeaders(),
              'Content-Type': 'application/json'
            },
            body: jsonEncode({'student_id': studentId}),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService getCareerPredictionXAI error: $e');
    }
    return null;
  }

  /// Get NetworkX Knowledge Graph data
  Future<Map<String, dynamic>?> getKnowledgeGraph() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/ai/knowledge-graph'),
              headers: await authHeaders())
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService getKnowledgeGraph error: $e');
    }
    return null;
  }

  /// Send Personalized RAG Chat query
  Future<Map<String, dynamic>?> sendRAGChat(
      String studentId, String message) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/ai/chat'),
            headers: {
              ...await authHeaders(),
              'Content-Type': 'application/json'
            },
            body: jsonEncode({
              'student_id': studentId,
              'message': message,
              'use_advanced_rag': true
            }),
          )
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService sendRAGChat error: $e');
    }
    return null;
  }
}
