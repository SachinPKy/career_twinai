import 'dart:math';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/skill_radar_chart.dart';
import '../../providers/student_provider.dart';

class WhatIfSimulatorScreen extends StatefulWidget {
  const WhatIfSimulatorScreen({super.key});

  @override
  State<WhatIfSimulatorScreen> createState() => _WhatIfSimulatorScreenState();
}

class _WhatIfSimulatorScreenState extends State<WhatIfSimulatorScreen> {
  String _selectedRole = "Data Analyst";

  final List<String> _roles = [
    "Data Analyst",
    "Cloud & DevOps Engineer",
    "Full Stack Developer",
    "Machine Learning Engineer",
    "Cybersecurity Specialist",
    "Mobile App Developer"
  ];

  // 6 Skill Dimensions (0-100)
  double _dsa = 65.0;
  double _systemDesign = 50.0;
  double _cloudDevops = 55.0;
  double _aiData = 80.0;
  double _webMobile = 60.0;
  double _softSkills = 75.0;

  double _cgpa = 8.1;
  int _certifications = 2;
  int _projects = 2;

  bool _isEvolutionMode = false;

  final Map<String, Map<String, double>> _benchmarks = {
    "Data Analyst": {
      "DSA & Coding": 55,
      "System Design": 40,
      "Cloud & DevOps": 45,
      "AI & Data": 90,
      "Web & Mobile": 35,
      "Soft Skills": 75,
      "base_salary": 8.5
    },
    "Cloud & DevOps Engineer": {
      "DSA & Coding": 60,
      "System Design": 85,
      "Cloud & DevOps": 95,
      "AI & Data": 40,
      "Web & Mobile": 50,
      "Soft Skills": 70,
      "base_salary": 12.0
    },
    "Full Stack Developer": {
      "DSA & Coding": 80,
      "System Design": 75,
      "Cloud & DevOps": 65,
      "AI & Data": 45,
      "Web & Mobile": 95,
      "Soft Skills": 70,
      "base_salary": 11.0
    },
    "Machine Learning Engineer": {
      "DSA & Coding": 85,
      "System Design": 70,
      "Cloud & DevOps": 60,
      "AI & Data": 95,
      "Web & Mobile": 40,
      "Soft Skills": 65,
      "base_salary": 14.5
    },
    "Cybersecurity Specialist": {
      "DSA & Coding": 65,
      "System Design": 85,
      "Cloud & DevOps": 80,
      "AI & Data": 50,
      "Web & Mobile": 45,
      "Soft Skills": 75,
      "base_salary": 10.5
    },
    "Mobile App Developer": {
      "DSA & Coding": 75,
      "System Design": 65,
      "Cloud & DevOps": 50,
      "AI & Data": 40,
      "Web & Mobile": 95,
      "Soft Skills": 75,
      "base_salary": 9.5
    }
  };

  @override
  void initState() {
    super.initState();
    final studentProvider =
        Provider.of<StudentProvider>(context, listen: false);
    final twin = studentProvider.backendDigitalTwin;
    if (twin != null) {
      final role = twin['target_role'] as String?;
      if (role != null && _roles.contains(role)) {
        _selectedRole = role;
      }
    }
  }

  // Mathematics: Vector Space Calculations
  Map<String, dynamic> _computeSimulation() {
    final bench = _benchmarks[_selectedRole]!;
    final List<double> studentVec = [
      _dsa,
      _systemDesign,
      _cloudDevops,
      _aiData,
      _webMobile,
      _softSkills
    ];
    final List<double> roleVec = [
      bench["DSA & Coding"]!,
      bench["System Design"]!,
      bench["Cloud & DevOps"]!,
      bench["AI & Data"]!,
      bench["Web & Mobile"]!,
      bench["Soft Skills"]!
    ];

    // 1. Cosine Similarity
    double dotProduct = 0.0;
    double normStudent = 0.0;
    double normRole = 0.0;
    for (int i = 0; i < 6; i++) {
      dotProduct += studentVec[i] * roleVec[i];
      normStudent += studentVec[i] * studentVec[i];
      normRole += roleVec[i] * roleVec[i];
    }
    normStudent = sqrt(normStudent);
    normRole = sqrt(normRole);
    final cosineSim = (normStudent == 0 || normRole == 0)
        ? 0.0
        : (dotProduct / (normStudent * normRole));

    // 2. Readiness Score Fitness
    double fitnessSum = 0.0;
    final List<double> weights = [0.20, 0.18, 0.18, 0.20, 0.14, 0.10];
    for (int i = 0; i < 6; i++) {
      fitnessSum += min(1.0, studentVec[i] / max(1.0, roleVec[i])) * weights[i];
    }
    final readinessScore = fitnessSum * 100;

    // 3. Sigmoid Placement Probability
    final cgpaBonus = (_cgpa - 6.0) * 3.5;
    final certBonus = min(12.0, _certifications * 3.0);
    final projBonus = min(12.0, _projects * 2.5);
    final effReadiness =
        readinessScore * 0.70 + cgpaBonus + certBonus + projBonus;

    final sigmoid = 1.0 / (1.0 + exp(-0.08 * (effReadiness - 60)));
    final placementProb = (sigmoid * 100).clamp(5.0, 99.0);

    // 4. CTC LPA Forecast
    final baseSalary = bench["base_salary"]!;
    final projectedCtc = baseSalary * (0.60 + 0.65 * (readinessScore / 100.0));

    // 5. Bottleneck Analysis
    final List<Map<String, dynamic>> bottlenecks = [];
    final labels = [
      "DSA & Coding",
      "System Design",
      "Cloud & DevOps",
      "AI & Data",
      "Web & Mobile",
      "Soft Skills"
    ];
    for (int i = 0; i < 6; i++) {
      final gap = roleVec[i] - studentVec[i];
      if (gap > 0) {
        // Boost calculation
        final tempVec = List<double>.from(studentVec);
        tempVec[i] = min(100.0, tempVec[i] + 20.0);
        double bFit = 0.0;
        for (int j = 0; j < 6; j++) {
          bFit += min(1.0, tempVec[j] / max(1.0, roleVec[j])) * weights[j];
        }
        final bScore = bFit * 100;
        final bEff = bScore * 0.70 + cgpaBonus + certBonus + projBonus;
        final bProb = (1.0 / (1.0 + exp(-0.08 * (bEff - 60)))) * 100;
        final gain = max(0.5, bProb - placementProb);

        bottlenecks.add({
          'name': labels[i],
          'current': studentVec[i],
          'target': roleVec[i],
          'gap': gap,
          'gain': gain.toStringAsFixed(1),
        });
      }
    }
    bottlenecks.sort(
        (a, b) => double.parse(b['gain']).compareTo(double.parse(a['gain'])));

    return {
      'cosine_sim': cosineSim,
      'cosine_percent': (cosineSim * 100).toStringAsFixed(1),
      'readiness': readinessScore.toStringAsFixed(1),
      'placement_prob': placementProb.toStringAsFixed(1),
      'placement_prob_val': placementProb,
      'projected_ctc': projectedCtc.toStringAsFixed(2),
      'bottlenecks': bottlenecks,
      'student_map': {
        "DSA & Coding": _dsa,
        "System Design": _systemDesign,
        "Cloud & DevOps": _cloudDevops,
        "AI & Data": _aiData,
        "Web & Mobile": _webMobile,
        "Soft Skills": _softSkills,
      },
      'benchmark_map': bench,
    };
  }

  @override
  Widget build(BuildContext context) {
    final sim = _computeSimulation();
    final studentMap = sim['student_map'] as Map<String, double>;
    final benchMap = sim['benchmark_map'] as Map<String, double>;
    final bottlenecks = sim['bottlenecks'] as List<Map<String, dynamic>>;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('What-If Digital Twin Lab',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.surface,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'Illustrative scenario using sample starting values. These formulas have not been validated against hiring or salary outcomes.'),
            const SizedBox(height: 12),
            // Target Role Header
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(
                      color: Colors.black12,
                      blurRadius: 8,
                      offset: Offset(0, 3)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.tune, color: Color(0xFF38BDF8), size: 22),
                          SizedBox(width: 8),
                          Text(
                            'Vector Simulation Lab',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF38BDF8).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFF38BDF8)),
                        ),
                        child: Text(
                          'Sim Fit: ${sim['cosine_percent']}%',
                          style: const TextStyle(
                              color: Color(0xFF38BDF8),
                              fontWeight: FontWeight.bold,
                              fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Select Target Career Benchmark:',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF334155),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF475569)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedRole,
                        dropdownColor: const Color(0xFF1E293B),
                        isExpanded: true,
                        icon: const Icon(Icons.keyboard_arrow_down,
                            color: Colors.white),
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14),
                        onChanged: (newRole) {
                          if (newRole != null) {
                            setState(() {
                              _selectedRole = newRole;
                            });
                          }
                        },
                        items: _roles.map((r) {
                          return DropdownMenuItem(value: r, child: Text(r));
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Top Visual Metrics
            Row(
              children: [
                Expanded(
                  child: _buildMetricTile(
                    title: 'Readiness Index',
                    value: '${sim['readiness']}%',
                    icon: Icons.speed,
                    color: AppColors.primary,
                    subtitle: 'Weighted Vector Fitness',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildMetricTile(
                    title: 'Scenario index',
                    value: '${sim['placement_prob']}%',
                    icon: Icons.psychology,
                    color: const Color(0xFF10B981),
                    subtitle: 'Modelled value',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildMetricTile(
                    title: 'Example CTC',
                    value: '${sim['projected_ctc']} LPA',
                    icon: Icons.payments_outlined,
                    color: const Color(0xFFF59E0B),
                    subtitle: 'Base Role Est.',
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // Radar Spider Web Chart Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Digital Twin Skill Radar Signature',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                          SizedBox(height: 2),
                          Text(
                              'Comparing Current Twin (Blue) vs Target Role (Amber)',
                              style: TextStyle(
                                  fontSize: 10,
                                  color: AppColors.onSurfaceVariant)),
                        ],
                      ),
                      IconButton(
                        icon: Icon(
                            _isEvolutionMode ? Icons.radar : Icons.timeline,
                            color: AppColors.primary),
                        tooltip: 'Toggle 6-Month Trajectory',
                        onPressed: () {
                          setState(() {
                            _isEvolutionMode = !_isEvolutionMode;
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!_isEvolutionMode)
                    SkillRadarChart(
                      studentVector: studentMap,
                      benchmarkVector: benchMap,
                    )
                  else
                    SizedBox(
                      height: 220,
                      child: LineChart(_buildEvolutionLineChart(
                          sim['placement_prob_val'] as double)),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Interactive Sliders Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('What-If Scenario Sliders',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _dsa = 65.0;
                      _systemDesign = 50.0;
                      _cloudDevops = 55.0;
                      _aiData = 80.0;
                      _webMobile = 60.0;
                      _softSkills = 75.0;
                      _cgpa = 8.1;
                      _certifications = 2;
                      _projects = 2;
                    });
                  },
                  icon: const Icon(Icons.refresh, size: 14),
                  label: const Text('Reset', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 6),

            _buildSliderRow("DSA & Algorithms", _dsa,
                (v) => setState(() => _dsa = v), Colors.blue),
            _buildSliderRow("System Design", _systemDesign,
                (v) => setState(() => _systemDesign = v), Colors.purple),
            _buildSliderRow("Cloud & DevOps", _cloudDevops,
                (v) => setState(() => _cloudDevops = v), Colors.teal),
            _buildSliderRow("AI & Data Science", _aiData,
                (v) => setState(() => _aiData = v), Colors.indigo),
            _buildSliderRow("Web & Mobile Frameworks", _webMobile,
                (v) => setState(() => _webMobile = v), Colors.orange),
            _buildSliderRow("Leadership & Soft Skills", _softSkills,
                (v) => setState(() => _softSkills = v), Colors.green),

            const Divider(height: 24),

            // Academic Variables & Projects
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('CGPA: ${_cgpa.toStringAsFixed(1)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12)),
                      Slider(
                        value: _cgpa,
                        min: 6.0,
                        max: 10.0,
                        divisions: 40,
                        activeColor: AppColors.primary,
                        onChanged: (v) => setState(() => _cgpa = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Certifications: $_certifications',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12)),
                      Slider(
                        value: _certifications.toDouble(),
                        min: 0,
                        max: 6,
                        divisions: 6,
                        activeColor: Colors.amber[700],
                        onChanged: (v) =>
                            setState(() => _certifications = v.round()),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Projects: $_projects',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12)),
                      Slider(
                        value: _projects.toDouble(),
                        min: 0,
                        max: 6,
                        divisions: 6,
                        activeColor: Colors.purple[700],
                        onChanged: (v) => setState(() => _projects = v.round()),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // Bottleneck ROI Recommendations
            if (bottlenecks.isNotEmpty) ...[
              const Text('High-Yield Marginal ROI Skills (Top Bottlenecks)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 4),
              const Text('Illustrative change after adding 20 skill points',
                  style: TextStyle(
                      fontSize: 11, color: AppColors.onSurfaceVariant)),
              const SizedBox(height: 10),
              ...bottlenecks.take(3).map((b) => _buildBottleneckCard(b)),
            ],

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 15, color: color)),
          const SizedBox(height: 2),
          Text(title,
              style:
                  const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
          Text(subtitle,
              style: const TextStyle(
                  fontSize: 8, color: AppColors.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _buildSliderRow(String title, double val,
      ValueChanged<double> onChanged, Color activeColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: activeColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${val.round()}/100',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: activeColor),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 4,
              activeTrackColor: activeColor,
              thumbColor: activeColor,
              overlayColor: activeColor.withOpacity(0.15),
            ),
            child: Slider(
              value: val,
              min: 10.0,
              max: 100.0,
              divisions: 90,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottleneckCard(Map<String, dynamic> b) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.amber[700],
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.bolt, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b['name'] as String,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  'Current: ${(b['current'] as double).round()} • Target: ${(b['target'] as double).round()} (Gap: ${(b['gap'] as double).round()})',
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.green[100],
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '+${b['gain']}% Offer Prob',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  color: Colors.green[900]),
            ),
          ),
        ],
      ),
    );
  }

  LineChartData _buildEvolutionLineChart(double currentProb) {
    final List<FlSpot> spots = [];
    for (int m = 0; m <= 6; m++) {
      final mFactor = m / 6.0;
      final prob =
          min(98.0, currentProb + (96.0 - currentProb) * mFactor * 0.85);
      spots.add(FlSpot(m.toDouble(), prob));
    }

    return LineChartData(
      gridData: const FlGridData(show: true, drawVerticalLine: false),
      titlesData: FlTitlesData(
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            getTitlesWidget: (val, meta) {
              final idx = val.toInt();
              return Text('M$idx',
                  style:
                      const TextStyle(fontSize: 10, color: Color(0xFF64748B)));
            },
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            getTitlesWidget: (val, meta) {
              return Text('${val.toInt()}%',
                  style:
                      const TextStyle(fontSize: 9, color: Color(0xFF64748B)));
            },
          ),
        ),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      ),
      borderData: FlBorderData(show: false),
      minX: 0,
      maxX: 6,
      minY: 20,
      maxY: 100,
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: true,
          color: AppColors.primary,
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: const FlDotData(show: true),
          belowBarData: BarAreaData(
            show: true,
            color: AppColors.primary.withOpacity(0.15),
          ),
        ),
      ],
    );
  }
}
