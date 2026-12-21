import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'api_service.dart';

class CertificateVerificationReport {
  final String status; // 'VERIFIED', 'FLAGGED', 'REJECTED'
  final int confidenceScore; // 0 to 100
  final String summary;
  final String rollNumber;
  final String candidateName;
  final String courseName;
  final int score;
  final String badge;
  final String offeringInstitute;
  final int creditsEarned;
  final String verificationUrl;
  final Map<String, bool> checks;
  final List<String> reasons;

  CertificateVerificationReport({
    required this.status,
    required this.confidenceScore,
    required this.summary,
    required this.rollNumber,
    required this.candidateName,
    required this.courseName,
    required this.score,
    required this.badge,
    required this.offeringInstitute,
    required this.creditsEarned,
    required this.verificationUrl,
    required this.checks,
    required this.reasons,
  });

  bool get isVerified => status == 'VERIFIED';

  factory CertificateVerificationReport.fromJson(Map<String, dynamic> json) {
    final details = json['extracted_details'] as Map<String, dynamic>? ?? {};
    final checksRaw = json['checks'] as Map<String, dynamic>? ?? {};

    return CertificateVerificationReport(
      status: json['status'] ?? 'REJECTED',
      confidenceScore: json['confidence_score'] ?? 0,
      summary: json['verification_summary'] ?? '',
      rollNumber: details['roll_number'] ?? 'NOT_FOUND',
      candidateName: details['candidate_name'] ?? 'Not detected',
      courseName: details['course_name'] ?? 'Not detected',
      score: (details['score'] as num?)?.toInt() ?? 0,
      badge: details['badge'] ?? 'Not detected',
      offeringInstitute: details['offering_institute'] ?? 'Not detected',
      creditsEarned: (details['credits_earned'] as num?)?.toInt() ?? 0,
      verificationUrl: checksRaw['has_nptel_header'] == true &&
              (details['roll_number']?.toString().startsWith('NPTEL') ?? false)
          ? (details['verification_url'] ?? '').toString()
          : '',
      checks: checksRaw.map((k, v) => MapEntry(k, v == true)),
      reasons: (json['reasons'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
    );
  }
}

class CertificateAnalyzerService {
  /// Screen certificate content through the backend; offline mode never claims authenticity.
  static Future<CertificateVerificationReport> analyzeCertificate({
    required List<int> fileBytes,
    required String fileName,
    required String studentId,
    required String studentName,
  }) async {
    try {
      final uri = Uri.parse('${ApiService.baseUrl}/certificates/verify');
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll(await ApiService.authHeaders());

      request.fields['student_id'] = studentId;
      request.fields['student_name'] = studentName;

      final multipartFile = http.MultipartFile.fromBytes(
        'file',
        fileBytes,
        filename: fileName,
      );
      request.files.add(multipartFile);

      final streamedResponse =
          await request.send().timeout(const Duration(seconds: 25));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        return CertificateVerificationReport.fromJson(decoded);
      }
    } catch (e) {
      debugPrint('CertificateAnalyzerService API call failed ($e).');
    }

    return _unavailableScreening(fileName, studentName);
  }

  static CertificateVerificationReport _unavailableScreening(
    String fileName,
    String studentName,
  ) {
    return CertificateVerificationReport(
      status: 'FLAGGED',
      confidenceScore: 0,
      summary:
          'Automated screening is unavailable. Check with the issuing organisation.',
      rollNumber: 'NOT_FOUND',
      candidateName: studentName.isEmpty ? 'Not detected' : studentName,
      courseName: 'Not detected',
      score: 0,
      badge: 'Pending review',
      offeringInstitute: 'Not detected',
      creditsEarned: 0,
      verificationUrl: '',
      checks: {
        'has_nptel_header': false,
        'valid_roll_number': false,
        'candidate_name_match': false,
        'valid_score': false,
        'authentic_issuer': false,
      },
      reasons: ['Backend screening could not be reached for $fileName.'],
    );
  }
}
