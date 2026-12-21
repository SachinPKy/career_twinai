import 'alerts/notification_center.dart';
import 'classes/classes_screen.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'dashboard/dashboard_screen.dart';
import 'courses/courses_screen.dart';
import 'twin/twin_overview_screen.dart';
import 'profile/profile_screen.dart';
import 'advisor/advisor_screen.dart';
import 'auth/login_screen.dart';
import '../services/auth_service.dart';

class MainNavigation extends StatefulWidget {
  final String userId;
  const MainNavigation({super.key, this.userId = ''});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;
  late PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onTabTapped(int index) {
    setState(() {
      _currentIndex = index;
    });
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _handleSignOut() async {
    await AuthService().signOut();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> studentPages = [
      DashboardScreen(onNavigateTab: _onTabTapped),
      CoursesScreen(userId: widget.userId),
      const TwinOverviewScreen(),
      AdvisorScreen(userId: widget.userId),
      const ProfileScreen(),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildAppBar('CareerTwin'),
      body: PageView(
        controller: _pageController,
        physics: const AlwaysScrollableScrollPhysics(),
        onPageChanged: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        children: studentPages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: _onTabTapped,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_outlined),
            activeIcon: Icon(Icons.dashboard, color: AppColors.primary),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.school_outlined),
            activeIcon: Icon(Icons.school, color: AppColors.primary),
            label: 'Learn',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.stars_outlined),
            activeIcon: Icon(Icons.stars, color: AppColors.primary),
            label: 'My Twin',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.forum_outlined),
            activeIcon: Icon(Icons.forum, color: AppColors.primary),
            label: 'Advisor',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            activeIcon: Icon(Icons.person, color: AppColors.primary),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(String title) {
    return AppBar(
      backgroundColor: AppColors.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.school, size: 18, color: Colors.white),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 17, height: 1.1)),
          ),
        ],
      ),
      actions: [
        if (widget.userId.isNotEmpty)
          AlertBell(uid: widget.userId, key: ValueKey(widget.userId)),
        if (MediaQuery.sizeOf(context).width < 420)
          IconButton(
              icon: const Icon(Icons.groups_outlined),
              tooltip: 'Classes',
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const ClassesScreen())))
        else
          TextButton.icon(
              icon: const Icon(Icons.groups_outlined),
              label: const Text('Classes'),
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const ClassesScreen()))),
        IconButton(
          icon: const Icon(Icons.logout_outlined,
              color: AppColors.onSurfaceVariant),
          tooltip: 'Sign Out',
          onPressed: _handleSignOut,
        ),
      ],
    );
  }
}
