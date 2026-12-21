import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../models/resume_model.dart';
import '../models/student_profile.dart';
import 'resume_builder_service.dart';

class PdfService {
  static List<pw.Widget> _extras(ResumeData data, {bool targeted = false}) {
    final entries = {
      if (!targeted &&
          data.careerObjective.isNotEmpty &&
          data.summary != data.careerObjective)
        'CAREER OBJECTIVE': data.careerObjective,
      if (targeted &&
          data.summary.isNotEmpty &&
          data.summary != data.careerObjective)
        'SUMMARY': data.summary,
      if (targeted && data.hackathonsList.isNotEmpty)
        'HACKATHONS': data.hackathonsList.join('\n'),
      if (targeted && data.softSkillsList.isNotEmpty)
        'SOFT SKILLS': data.softSkillsList.join(' · '),
      ...data.additionalSections
    };
    return [
      for (final e in entries.entries) ...[
        pw.SizedBox(height: 8),
        _buildSectionHeader(e.key),
        pw.SizedBox(height: 4),
        for (final line in e.value.split('\n'))
          pw.Text(line, style: pw.TextStyle(fontSize: 9.5, color: _textDark))
      ]
    ];
  }

  static final PdfColor _navyAccent = PdfColor.fromHex('#1B365D');
  static final PdfColor _textDark = PdfColor.fromHex('#111111');
  static final PdfColor _textSubtle = PdfColor.fromHex('#444444');

  /// Embedded fonts keep Unicode symbols (including ₹, bullets and accented
  /// names) in exported PDFs instead of relying on viewer-installed fonts.
  static Future<pw.ThemeData> _resumeTheme() async {
    final base =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    final bold =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
    final italic =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Italic.ttf'));
    final boldItalic = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Roboto-BoldItalic.ttf'));
    return pw.ThemeData.withFont(
      base: base,
      bold: bold,
      italic: italic,
      boldItalic: boldItalic,
    );
  }

  // =========================================================================
  // 1. STANDARD TECHNICAL RESUME (Exact layout match for Uploaded PDF 1)
  // =========================================================================
  static Future<Uint8List> generateStandardResumePdf(ResumeData data) async {
    final pdf = pw.Document(theme: await _resumeTheme());

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (pw.Context context) {
          return [
            // Header - Centered Large Name & Contact Line
            pw.Center(
              child: pw.Column(
                children: [
                  pw.Text(
                    data.fullName.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: _textDark,
                      letterSpacing: 1.5,
                    ),
                  ),
                  if (data.applicantTitle.isNotEmpty)
                    pw.Text(data.applicantTitle,
                        style: pw.TextStyle(fontSize: 11, color: _textDark)),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    [data.location, data.phone, data.email]
                        .where((s) => s.isNotEmpty)
                        .join(' | '),
                    style: pw.TextStyle(fontSize: 9.5, color: _textSubtle),
                  ),
                  pw.Text(
                    [data.linkedinUrl, data.githubUrl]
                        .where((s) => s.isNotEmpty)
                        .join(' | '),
                    style: pw.TextStyle(fontSize: 9.5, color: _textSubtle),
                  ),
                ],
              ),
            ),
            if (data.containsSampleData) ...[
              pw.SizedBox(height: 6),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(5),
                color: PdfColor.fromHex('#FFF3E0'),
                child: pw.Text(
                  'DEMO CONTENT: Replace sample entries with verified personal details before submitting.',
                  style: pw.TextStyle(
                    fontSize: 8,
                    color: PdfColor.fromHex('#70421F'),
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
            pw.SizedBox(height: 10),

            // PROFESSIONAL SUMMARY
            if (data.summary.isNotEmpty) ...[
              _buildSectionHeader('PROFESSIONAL SUMMARY'),
              pw.SizedBox(height: 4),
              pw.Text(
                data.summary,
                style:
                    pw.TextStyle(fontSize: 9.5, height: 1.3, color: _textDark),
              ),
              pw.SizedBox(height: 10),
            ],

            // EDUCATION
            if (data.educationList.isNotEmpty) ...[
              _buildSectionHeader('EDUCATION'),
              pw.SizedBox(height: 4),
              ...data.educationList.map(
                (edu) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      if (edu.degreeTitle.isNotEmpty)
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Expanded(
                                child: pw.Text(
                              edu.degreeTitle,
                              style: pw.TextStyle(
                                  fontSize: 10,
                                  fontWeight: pw.FontWeight.bold,
                                  color: _textDark),
                            )),
                          ],
                        ),
                      pw.Text(
                        [edu.institution, edu.yearRange, edu.scoreMetric]
                            .where((s) => s.isNotEmpty)
                            .join(' | '),
                        style: pw.TextStyle(fontSize: 9.5, color: _textDark),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
            ],

            // TECHNICAL SKILLS
            if (data.skillsMatrix.isNotEmpty) ...[
              _buildSectionHeader('TECHNICAL SKILLS'),
              pw.SizedBox(height: 4),
              ...data.skillsMatrix.map(
                (cat) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 3),
                  child: pw.RichText(
                    text: pw.TextSpan(
                      style: pw.TextStyle(fontSize: 9.5, color: _textDark),
                      children: [
                        pw.TextSpan(
                          text: '${cat.category}: ',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        pw.TextSpan(text: cat.skills.join(', ')),
                      ],
                    ),
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
            ],

            // PROJECTS
            if (data.projects.isNotEmpty) ...[
              _buildSectionHeader('PROJECTS'),
              pw.SizedBox(height: 4),
              ...data.projects.map(
                (proj) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 8),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        proj.title,
                        style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: _textDark),
                      ),
                      pw.Text(
                        [proj.subtitle, proj.techStack]
                            .where((s) => s.isNotEmpty)
                            .join(' | '),
                        style: pw.TextStyle(
                            fontSize: 9,
                            fontStyle: pw.FontStyle.italic,
                            color: _textSubtle),
                      ),
                      pw.SizedBox(height: 2),
                      ...proj.bullets.map(
                        (b) => pw.Padding(
                          padding: const pw.EdgeInsets.only(left: 6, bottom: 2),
                          child: pw.Row(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('• ',
                                  style: pw.TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: pw.FontWeight.bold)),
                              pw.Expanded(
                                child: pw.Text(b,
                                    style: pw.TextStyle(
                                        fontSize: 9.5,
                                        height: 1.25,
                                        color: _textDark)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 6),
            ],

            // EXPERIENCE & INTERNSHIPS
            if (data.experiences.isNotEmpty) ...[
              _buildSectionHeader('EXPERIENCE & INTERNSHIPS'),
              pw.SizedBox(height: 4),
              ...data.experiences.map(
                (exp) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(exp.role,
                          style: pw.TextStyle(
                              fontSize: 10,
                              fontWeight: pw.FontWeight.bold,
                              color: _textDark)),
                      if (exp.duration.isNotEmpty)
                        pw.Text(exp.duration,
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontStyle: pw.FontStyle.italic,
                                color: _textSubtle)),
                      pw.SizedBox(height: 2),
                      ...exp.bullets.map(
                        (b) => pw.Padding(
                          padding: const pw.EdgeInsets.only(left: 6, bottom: 2),
                          child: pw.Row(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('• ',
                                  style: pw.TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: pw.FontWeight.bold)),
                              pw.Expanded(
                                  child: pw.Text(b,
                                      style: pw.TextStyle(
                                          fontSize: 9.5, color: _textDark))),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 6),
            ],

            // HACKATHONS & EVENTS
            if (data.hackathonsList.isNotEmpty) ...[
              _buildSectionHeader('HACKATHONS & EVENTS'),
              pw.SizedBox(height: 4),
              ...data.hackathonsList.map(
                (h) => pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 6, bottom: 2),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('• ',
                          style: pw.TextStyle(
                              fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                      pw.Expanded(
                          child: pw.Text(h,
                              style: pw.TextStyle(
                                  fontSize: 9.5, color: _textDark))),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
            ],

            if (data.groupedCertifications.isNotEmpty) ...[
              _buildSectionHeader('CERTIFICATIONS'),
              pw.SizedBox(height: 4),
              for (final group in data.groupedCertifications) ...[
                pw.Text(group.issuer,
                    style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _textDark)),
                for (final certificate in group.certifications)
                  pw.Text('• $certificate',
                      style: pw.TextStyle(fontSize: 9, color: _textDark)),
                pw.SizedBox(height: 5),
              ],
            ],

            // TRAINING
            if (data.trainingList.isNotEmpty) ...[
              _buildSectionHeader('TRAINING'),
              pw.SizedBox(height: 4),
              ...data.trainingList.map(
                (t) => pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 6, bottom: 2),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('• ',
                          style: pw.TextStyle(
                              fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                      pw.Expanded(
                          child: pw.Text(t,
                              style: pw.TextStyle(
                                  fontSize: 9.5, color: _textDark))),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
            ],

            // ACHIEVEMENTS
            if (data.achievementsList.isNotEmpty) ...[
              _buildSectionHeader('ACHIEVEMENTS'),
              pw.SizedBox(height: 4),
              ...data.achievementsList.map(
                (a) => pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 6, bottom: 2),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('• ',
                          style: pw.TextStyle(
                              fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                      pw.Expanded(
                          child: pw.Text(a,
                              style: pw.TextStyle(
                                  fontSize: 9.5, color: _textDark))),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
            ],

            ..._extras(data),
            // SOFT SKILLS
            if (data.softSkillsList.isNotEmpty) ...[
              _buildSectionHeader('SOFT SKILLS'),
              pw.SizedBox(height: 4),
              pw.Text(
                _cleanText(data.softSkillsList.join('  |  ')),
                style: pw.TextStyle(fontSize: 9.5, color: _textDark),
              ),
            ],
          ];
        },
      ),
    );

    return pdf.save();
  }

  // =========================================================================
  // 2. TARGETED INDUSTRY CV (Exact layout match for Uploaded PDF 2)
  // =========================================================================
  static Future<Uint8List> generateTargetedCvPdf(ResumeData data) async {
    final pdf = pw.Document(theme: await _resumeTheme());

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (pw.Context context) {
          return [
            // Header - Left Aligned Name & Subtitle
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  data.fullName.toUpperCase(),
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                    color: _textDark,
                    letterSpacing: 1.5,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  data.applicantTitle,
                  style: pw.TextStyle(
                      fontSize: 10.5,
                      fontWeight: pw.FontWeight.bold,
                      color: _textDark),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  [data.location, data.phone, data.email]
                      .where((s) => s.isNotEmpty)
                      .join(' | '),
                  style: pw.TextStyle(fontSize: 9.5, color: _textSubtle),
                ),
                pw.Text(
                  [data.linkedinUrl, data.githubUrl]
                      .where((s) => s.isNotEmpty)
                      .join(' | '),
                  style: pw.TextStyle(fontSize: 9.5, color: _textSubtle),
                ),
              ],
            ),
            if (data.containsSampleData) ...[
              pw.SizedBox(height: 6),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(5),
                color: PdfColor.fromHex('#FFF3E0'),
                child: pw.Text(
                  'DEMO CONTENT: Replace sample entries with verified personal details before submitting.',
                  style: pw.TextStyle(
                    fontSize: 8,
                    color: PdfColor.fromHex('#70421F'),
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
            pw.SizedBox(height: 10),

            // CAREER OBJECTIVE
            if (data.careerObjective.isNotEmpty) ...[
              _buildSectionHeader('CAREER OBJECTIVE'),
              pw.SizedBox(height: 4),
              pw.Text(
                data.careerObjective,
                style:
                    pw.TextStyle(fontSize: 9.5, height: 1.3, color: _textDark),
              ),
              pw.SizedBox(height: 10),
            ],

            // ACADEMIC RECORD
            if (data.educationList.isNotEmpty) ...[
              _buildSectionHeader('ACADEMIC RECORD'),
              pw.SizedBox(height: 4),
              ...data.educationList.map(
                (edu) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        flex: 4,
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              edu.degreeTitle,
                              style: pw.TextStyle(
                                  fontSize: 10,
                                  fontWeight: pw.FontWeight.bold,
                                  color: _textDark),
                            ),
                            pw.Text(
                              edu.institution,
                              style:
                                  pw.TextStyle(fontSize: 9, color: _textSubtle),
                            ),
                          ],
                        ),
                      ),
                      pw.Expanded(
                        flex: 1,
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.end,
                          children: [
                            pw.Text(
                              edu.yearRange,
                              style:
                                  pw.TextStyle(fontSize: 9.5, color: _textDark),
                            ),
                            pw.Text(
                              edu.scoreMetric,
                              style: pw.TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: pw.FontWeight.bold,
                                  color: _textDark),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (data.academicNote.isNotEmpty) ...[
                pw.SizedBox(height: 2),
                pw.Text(
                  data.academicNote,
                  style: pw.TextStyle(
                      fontSize: 8.5,
                      fontStyle: pw.FontStyle.italic,
                      color: _textSubtle),
                ),
              ],
              pw.SizedBox(height: 10),
            ],

            // STRENGTHS RELEVANT TO ROLE
            if (data.strengthsList.isNotEmpty) ...[
              _buildSectionHeader('STRENGTHS'),
              pw.SizedBox(height: 4),
              ...data.strengthsList.map(
                (s) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(
                        width: 110,
                        child: pw.Text(
                          s.title,
                          style: pw.TextStyle(
                              fontSize: 9.5,
                              fontWeight: pw.FontWeight.bold,
                              color: _textDark),
                        ),
                      ),
                      pw.Expanded(
                        child: pw.Text(
                          s.description,
                          style: pw.TextStyle(
                              fontSize: 9, height: 1.25, color: _textDark),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
            ],

            // PROJECTS - DEMONSTRATED APPLICATION
            if (data.projects.isNotEmpty) ...[
              _buildSectionHeader('PROJECTS - DEMONSTRATED APPLICATION'),
              pw.SizedBox(height: 4),
              ...data.projects.map(
                (proj) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 8),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        proj.title,
                        style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: _textDark),
                      ),
                      pw.Text(
                        [proj.subtitle, proj.techStack]
                            .where((s) => s.isNotEmpty)
                            .join(' | '),
                        style: pw.TextStyle(
                            fontSize: 8.5,
                            fontStyle: pw.FontStyle.italic,
                            color: _textSubtle),
                      ),
                      pw.SizedBox(height: 2),
                      ...proj.bullets.map(
                        (b) => pw.Padding(
                          padding: const pw.EdgeInsets.only(left: 6, bottom: 2),
                          child: pw.Row(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('• ',
                                  style: pw.TextStyle(
                                      fontSize: 9,
                                      fontWeight: pw.FontWeight.bold)),
                              pw.Expanded(
                                child: pw.Text(b,
                                    style: pw.TextStyle(
                                        fontSize: 9,
                                        height: 1.25,
                                        color: _textDark)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 6),
            ],

            // INTERNSHIP & TRAINING
            if (data.experiences.isNotEmpty) ...[
              _buildSectionHeader('EXPERIENCE & TRAINING'),
              pw.SizedBox(height: 4),
              ...data.experiences.map(
                (exp) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(
                        width: 110,
                        child: pw.Text(
                          [exp.role, exp.duration]
                              .where((s) => s.isNotEmpty)
                              .join(' · '),
                          style: pw.TextStyle(
                              fontSize: 9.5,
                              fontWeight: pw.FontWeight.bold,
                              color: _textDark),
                        ),
                      ),
                      pw.Expanded(
                        child: pw.Text(
                          exp.bullets.join(' '),
                          style: pw.TextStyle(fontSize: 9, color: _textDark),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
            ],

            if (data.groupedCertifications.isNotEmpty) ...[
              _buildSectionHeader('CERTIFICATIONS'),
              pw.SizedBox(height: 4),
              for (final group in data.groupedCertifications) ...[
                pw.Text(group.issuer,
                    style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _textDark)),
                for (final certificate in group.certifications)
                  pw.Text('• $certificate',
                      style: pw.TextStyle(fontSize: 9, color: _textDark)),
                pw.SizedBox(height: 5),
              ],
            ],

            // TECHNICAL PROFICIENCY
            if (data.skillsMatrix.isNotEmpty) ...[
              _buildSectionHeader('TECHNICAL PROFICIENCY'),
              pw.SizedBox(height: 4),
              ...data.skillsMatrix.map(
                (cat) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 3),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(
                        width: 110,
                        child: pw.Text(
                          cat.category,
                          style: pw.TextStyle(
                              fontSize: 9.5,
                              fontWeight: pw.FontWeight.bold,
                              color: _textDark),
                        ),
                      ),
                      pw.Expanded(
                        child: pw.Text(
                          cat.skills.join(', '),
                          style: pw.TextStyle(fontSize: 9, color: _textDark),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
            ],

            // EXTRACURRICULAR & ACHIEVEMENTS
            if (data.achievementsList.isNotEmpty) ...[
              _buildSectionHeader('EXTRACURRICULAR & ACHIEVEMENTS'),
              pw.SizedBox(height: 4),
              ...data.achievementsList.map(
                (a) => pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 6, bottom: 2),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('• ',
                          style: pw.TextStyle(
                              fontSize: 9, fontWeight: pw.FontWeight.bold)),
                      pw.Expanded(
                          child: pw.Text(a,
                              style:
                                  pw.TextStyle(fontSize: 9, color: _textDark))),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
            ],

            ..._extras(data, targeted: true),
            // PERSONAL DETAILS
            if (data.personalDetails.dob.isNotEmpty) ...[
              _buildSectionHeader('PERSONAL DETAILS'),
              pw.SizedBox(height: 4),
              _buildDetailRow('Date of Birth', data.personalDetails.dob),
              _buildDetailRow("Father's Name", data.personalDetails.fatherName),
              _buildDetailRow('Nationality', data.personalDetails.nationality),
              _buildDetailRow('Languages', data.personalDetails.languages),
              _buildDetailRow(
                  'Permanent Address', data.personalDetails.permanentAddress),
              _buildDetailRow(
                  'Willing to relocate', data.personalDetails.relocate),
              pw.SizedBox(height: 10),
            ],

            // DECLARATION
            if (data.declaration.statement.isNotEmpty) ...[
              _buildSectionHeader('DECLARATION'),
              pw.SizedBox(height: 4),
              pw.Text(
                data.declaration.statement,
                style: pw.TextStyle(fontSize: 9, color: _textDark),
              ),
              pw.SizedBox(height: 12),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Place: ${data.declaration.place}',
                          style: pw.TextStyle(fontSize: 9, color: _textDark)),
                      pw.Text('Date: ${data.declaration.date}',
                          style: pw.TextStyle(fontSize: 9, color: _textDark)),
                    ],
                  ),
                  pw.Text(
                    data.declaration.signName.toUpperCase(),
                    style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _textDark),
                  ),
                ],
              ),
            ],
          ];
        },
      ),
    );

    return pdf.save();
  }

  // =========================================================================
  // =========================================================================
  // HELPER WIDGETS & SANITIZATION
  // =========================================================================
  static String _cleanText(String input) {
    // Preserve the user's exact characters. Resume PDFs embed a Unicode font
    // so punctuation and currency symbols survive across PDF viewers.
    return input;
  }

  static pw.Widget _buildSectionHeader(String title) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _cleanText(title),
          style: pw.TextStyle(
            fontSize: 11,
            fontWeight: pw.FontWeight.bold,
            color: _navyAccent,
            letterSpacing: 0.8,
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Container(
          height: 1.2,
          color: _navyAccent,
        ),
      ],
    );
  }

  static pw.Widget _buildDetailRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 110,
            child: pw.Text(
              _cleanText(label),
              style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                  color: _textDark),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              _cleanText(value),
              style: pw.TextStyle(fontSize: 9, color: _textDark),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // DOWNLOAD & PRINT PDF ACTION
  // =========================================================================
  static Future<void> downloadCv(StudentProfile profile,
      {bool isTargetedCv = false, ResumeData? customData}) async {
    final ResumeBuilderService service = ResumeBuilderService();
    final data = customData ?? service.generateDefaultResume(profile);
    final pdfBytes = isTargetedCv
        ? await generateTargetedCvPdf(data)
        : await generateStandardResumePdf(data);

    final filename = isTargetedCv
        ? 'CV_${data.fullName.replaceAll(' ', '_')}.pdf'
        : 'Resume_${data.fullName.replaceAll(' ', '_')}.pdf';

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name: filename,
    );
  }
}
