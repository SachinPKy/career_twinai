import 'opportunity_match.dart';
import '../models/job_role.dart';
import '../models/student_profile.dart';
import 'ai_model_service.dart';

class SkillGapAnalysis {
  final JobRole targetRole;
  final double readinessPercentage;
  final List<String> acquiredSkills;
  final List<String> missingSkills;

  SkillGapAnalysis({
    required this.targetRole,
    required this.readinessPercentage,
    required this.acquiredSkills,
    required this.missingSkills,
  });
}

class CareerGuidanceService {
  /// Perform Skill Gap Analysis for Student against Target Job Role
  SkillGapAnalysis calculateSkillGap(StudentProfile profile, JobRole role) {
    final match = OpportunityMatch(
        profile.toMap(), {'requiredSkills': role.requiredSkills});
    return SkillGapAnalysis(
      targetRole: role,
      readinessPercentage: match.requirements.isEmpty
          ? 0
          : 100 * match.covered / match.requirements.length,
      acquiredSkills: match.requirements
          .where((s) => match.known.contains(canonical(s)))
          .toList(),
      missingSkills: match.missing,
    );
  }

  /// Generate personalized 4-Week Action Plan via Multi-Model AI Service
  Future<String> generateAiRoadmap(SkillGapAnalysis gap) async {
    try {
      final prompt = '''
Recommend a four-week plan for a student interested in ${gap.targetRole.title}.
Recorded skills: ${gap.acquiredSkills.join(', ')}.
Gaps: ${gap.missingSkills.join(', ')}.
Suggest one feasible exercise per week, including a measurable result and a way to seek feedback.
Use plain text and four short paragraphs starting with Week 1 through Week 4.
Do not invent courses, dates, job openings, achievements or probabilities.
''';
      final reply = await AiModelService().generateResponse(prompt);
      if (reply.trim().isNotEmpty) return 'AI suggestion\n\n${reply.trim()}';
    } catch (_) {
      // Advice is also available without a model key.
    }
    final focus =
        gap.missingSkills.isEmpty ? gap.acquiredSkills : gap.missingSkills;
    final skill = focus.isEmpty ? gap.targetRole.title : focus.first;
    return '''Local plan for $skill

Week 1   Ask a student or a campus team about a recurring problem. Agree on one measurable outcome and find public or sample data.

Week 2   ${practiceTask(skill)}

Week 3   Ask a classmate to reproduce the result. Record one failure and what you changed.

Week 4   Link your work in Experience history. Include the outcome and one limitation. Get feedback before applying.''';
  }
}
