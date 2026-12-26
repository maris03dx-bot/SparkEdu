import 'package:material_ui/material_ui.dart';

import 'career/career_explorer_screen.dart';
import 'career/career_roadmap_screen.dart';
import 'career/skill_development_screen.dart';
import 'career/interview_arena_screen.dart';
import 'career/placement_readiness_screen.dart';
import 'career/widgets/career_workspace.dart';

class CareerGuidanceScreen extends StatelessWidget {
  const CareerGuidanceScreen({super.key});

  static const _tools = [
    (
      title: 'Career Explorer',
      description: 'Discover career paths that may suit your interests.',
      icon: Icons.explore_outlined,
      color: CareerTheme.purple,
      screen: CareerExplorerScreen(),
    ),
    (
      title: 'Career Roadmap',
      description: 'Build a structured path toward your career goal.',
      icon: Icons.timeline_rounded,
      color: CareerTheme.blue,
      screen: CareerRoadmapScreen(),
    ),
    (
      title: 'Skill Development',
      description: 'Develop skills and track practical activities.',
      icon: Icons.track_changes_rounded,
      color: CareerTheme.teal,
      screen: SkillDevelopmentScreen(),
    ),
    (
      title: 'Interview Arena',
      description: 'Practice interviews and receive AI feedback.',
      icon: Icons.record_voice_over_outlined,
      color: CareerTheme.orange,
      screen: InterviewArenaScreen(),
    ),
    (
      title: 'Placement Readiness',
      description: 'Prepare for applications and placement interviews.',
      icon: Icons.work_outline,
      color: CareerTheme.green,
      screen: PlacementReadinessScreen(),
    ),
  ];

  Widget _hero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF5535B0), Color(0xFF9276E8)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.explore_rounded, color: Colors.white, size: 46),
          SizedBox(height: 16),
          Text(
            'Your future starts here',
            style: TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Explore career opportunities, build valuable '
            'skills and prepare confidently for your future.',
            style: TextStyle(color: Colors.white, fontSize: 14, height: 1.6),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CareerTheme.background,
      appBar: AppBar(
        title: const Text('SparkAI Career Guidance'),
        backgroundColor: CareerTheme.purple,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _hero(),
                  const SizedBox(height: 24),
                  const Text(
                    'Your career journey',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Choose a workspace to get started.',
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(_tools.length, (index) {
                    final tool = _tools[index];

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => tool.screen),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(17),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: tool.color.withValues(alpha: 0.15),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(13),
                                  decoration: BoxDecoration(
                                    color: tool.color.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    tool.icon,
                                    color: tool.color,
                                    size: 30,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tool.title,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        tool.description,
                                        style: const TextStyle(
                                          color: Colors.grey,
                                          height: 1.4,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(Icons.chevron_right, color: tool.color),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                  const Text(
                    'AI guidance supports career exploration '
                    'and learning. Progress is session-based, '
                    'and employment outcomes are not guaranteed.',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
