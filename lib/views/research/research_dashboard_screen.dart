import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/api_service.dart';

class ResearchDashboardScreen extends StatefulWidget {
  const ResearchDashboardScreen({super.key});

  @override
  State<ResearchDashboardScreen> createState() =>
      _ResearchDashboardScreenState();
}

class _ResearchDashboardScreenState extends State<ResearchDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _apiService = ApiService();
  bool _isLoading = true;
  Map<String, dynamic>? _mlEvaluations;
  Map<String, dynamic>? _ragEvaluations;
  Map<String, dynamic>? _trainingMetadata;
  Map<String, dynamic>? _systemStatus;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadResearchData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadResearchData() async {
    setState(() => _isLoading = true);
    final results = await Future.wait([
      _apiService.getMLEvaluations(),
      _apiService.getRAGEvaluations(),
      _apiService.getSystemStatus(),
    ]);
    final mlData = results[0];
    final ragData = results[1];
    final statusData = results[2];

    if (mounted) {
      setState(() {
        _mlEvaluations = mlData?['model_evaluations'];
        _trainingMetadata = mlData?['training_metadata'];
        _ragEvaluations = ragData;
        _systemStatus = statusData;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.science, color: AppColors.primary),
            SizedBox(width: 8),
            Text('AI/ML & RAG Research Dashboard',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.onSurfaceVariant,
          indicatorColor: AppColors.primary,
          tabs: const [
            Tab(text: 'ML Models (Classifier)'),
            Tab(text: 'RAG A/B Benchmarks'),
            Tab(text: 'Ablation Study'),
            Tab(text: 'System Readiness'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildMLModelsTab(),
                _buildRAGBenchmarkingTab(),
                _buildAblationStudyTab(),
                _buildSystemReadinessTab(),
              ],
            ),
    );
  }

  Widget _buildMLModelsTab() {
    final evals = _mlEvaluations ?? <String, dynamic>{};
    final metadata = _trainingMetadata ?? <String, dynamic>{};

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('📊 Multi-Model Career Classifier Comparison',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 4),
                Text(
                  evals.isEmpty
                      ? 'Evaluation data is unavailable. Start the backend to train and compare the classifiers.'
                      : 'Holdout evaluation on ${metadata['sample_count'] ?? 'synthetic'} generated student profiles (${metadata['split_strategy'] ?? 'split details unavailable'}).',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.onSurfaceVariant),
                ),
                if (metadata['limitations'] != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.tertiaryFixed.withOpacity(0.25),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      metadata['limitations'].toString(),
                      style: const TextStyle(
                          fontSize: 11,
                          height: 1.4,
                          color: AppColors.onSurfaceVariant),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Algorithm')),
                      DataColumn(label: Text('Accuracy')),
                      DataColumn(label: Text('Precision')),
                      DataColumn(label: Text('Recall')),
                      DataColumn(label: Text('F1-Score')),
                    ],
                    rows: evals.entries.map((e) {
                      final m = e.value as Map<String, dynamic>;
                      return DataRow(cells: [
                        DataCell(Text(e.key,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold))),
                        DataCell(Text('${m['accuracy']}%')),
                        DataCell(Text('${m['precision']}%')),
                        DataCell(Text('${m['recall']}%')),
                        DataCell(Text('${m['f1_score']}%')),
                      ]);
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRAGBenchmarkingTab() {
    final ab = _ragEvaluations?['ab_comparison'] as List<dynamic>? ?? [];
    if (ab.isEmpty) return _buildBenchmarkUnavailable();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🔬 RAG Architecture A/B Benchmark Results',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('System')),
                      DataColumn(label: Text('Recall@K')),
                      DataColumn(label: Text('MRR')),
                      DataColumn(label: Text('Faithfulness')),
                      DataColumn(label: Text('Groundedness')),
                      DataColumn(label: Text('Latency (ms)')),
                    ],
                    rows: ab.map((item) {
                      final m = item as Map<String, dynamic>;
                      final isAdvanced = m['system'].contains('System C');
                      return DataRow(cells: [
                        DataCell(Text(m['system'],
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isAdvanced ? AppColors.primary : null))),
                        DataCell(Text('${m['recall_at_k']}')),
                        DataCell(Text('${m['mrr']}')),
                        DataCell(Text('${m['faithfulness']}')),
                        DataCell(Text('${m['groundedness']}')),
                        DataCell(Text('${m['latency_ms']} ms')),
                      ]);
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAblationStudyTab() {
    final ablation = _ragEvaluations?['ablation_study'] as List<dynamic>? ?? [];
    if (ablation.isEmpty) return _buildBenchmarkUnavailable();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('⚙️ RAG Component Ablation Study',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 4),
                const Text(
                    'Measures performance gains contributed by each technical pipeline component.',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.onSurfaceVariant)),
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Pipeline Component Layer')),
                      DataColumn(label: Text('MRR')),
                      DataColumn(label: Text('Faithfulness')),
                      DataColumn(label: Text('Recall@5')),
                    ],
                    rows: ablation.map((item) {
                      final m = item as Map<String, dynamic>;
                      return DataRow(cells: [
                        DataCell(Text(m['configuration'],
                            style:
                                const TextStyle(fontWeight: FontWeight.w600))),
                        DataCell(Text('${m['mrr']}')),
                        DataCell(Text('${m['faithfulness']}')),
                        DataCell(Text('${m['recall_at_5']}')),
                      ]);
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBenchmarkUnavailable() {
    final message = _ragEvaluations?['message']?.toString() ??
        'RAG benchmark results are unavailable. Run a labeled evaluation to populate this view.';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.fact_check_outlined,
                      size: 40, color: AppColors.primary),
                  const SizedBox(height: 12),
                  const Text('No measured benchmark yet',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: AppColors.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSystemReadinessTab() {
    final status = _systemStatus;
    if (status == null) return _buildBenchmarkUnavailable();
    final providers = status['providers'] as Map<String, dynamic>? ?? {};
    final retrieval = status['retrieval'] as Map<String, dynamic>? ?? {};
    final careerModel = status['career_model'] as Map<String, dynamic>? ?? {};

    Widget statusRow(String label, String detail, bool active) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(active ? Icons.check_circle : Icons.info_outline,
                  size: 18,
                  color:
                      active ? AppColors.tertiary : AppColors.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(label,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(detail,
                        style: const TextStyle(
                            fontSize: 11,
                            height: 1.4,
                            color: AppColors.onSurfaceVariant)),
                  ])),
            ],
          ),
        );

    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Live system readiness',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text(
                      'Configuration checks only; API keys are never exposed.',
                      style: TextStyle(
                          fontSize: 12, color: AppColors.onSurfaceVariant)),
                  const SizedBox(height: 12),
                  ...['gemini', 'grok', 'groq', 'nvidia_nim'].map((key) {
                    final provider =
                        providers[key] as Map<String, dynamic>? ?? {};
                    final configured = provider['configured'] == true;
                    final title = key == 'nvidia_nim'
                        ? 'NVIDIA NIM'
                        : key[0].toUpperCase() + key.substring(1);
                    return statusRow(
                        title,
                        configured
                            ? 'Provider key configured on backend'
                            : 'Not configured; fallback provider may be used',
                        configured);
                  }),
                  const Divider(),
                  statusRow(
                      'Embedding & retrieval',
                      '${retrieval['embedding_mode'] ?? 'Unknown'} · ${retrieval['embedding_dimensions'] ?? '—'} dimensions · ${retrieval['vector_chunks_loaded'] ?? 0} chunks loaded',
                      (retrieval['vector_chunks_loaded'] ?? 0) > 0),
                  statusRow(
                      'Career knowledge graph',
                      '${retrieval['knowledge_graph_nodes'] ?? 0} nodes · ${retrieval['knowledge_graph_edges'] ?? 0} prerequisite links',
                      (retrieval['knowledge_graph_nodes'] ?? 0) > 0),
                  statusRow(
                      'LangGraph',
                      retrieval['langgraph_available'] == true
                          ? 'Compiled state graph is available'
                          : 'Programmatic RAG fallback is active',
                      retrieval['langgraph_available'] == true),
                  const Divider(),
                  statusRow(
                      'Career classifier',
                      careerModel['pickle_model_loaded'] == true
                          ? 'Saved model loaded: ${careerModel['model_status']}'
                          : 'No saved production model; rule-based prediction fallback is active',
                      careerModel['pickle_model_loaded'] == true),
                  if (careerModel['synthetic_benchmark_trained'] == true)
                    statusRow(
                        'Research benchmark',
                        '${careerModel['benchmark_sample_count']} synthetic profiles used for model comparison. These are not real placement outcomes.',
                        false),
                ],
              ))),
    ]);
  }
}
