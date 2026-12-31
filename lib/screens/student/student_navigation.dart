import 'package:material_ui/material_ui.dart';

import '../../ai/spark_ai_screen.dart';
import '../../utils/logout_helper.dart';
import '../communication/communication_home.dart';
import 'events_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'student_notifications_screen.dart';

class StudentNavigation extends StatefulWidget {
  const StudentNavigation({super.key});

  @override
  State<StudentNavigation> createState() => _StudentNavigationState();
}

class _StudentNavigationState extends State<StudentNavigation> {
  int currentIndex = 0;

  static const _screens = <Widget>[
    HomeScreen(),
    CommunicationHome(),
    EventsScreen(),
    SparkAIScreen(),
    ProfileScreen(),
  ];

  static const _titles = <String>[
    'SparkEdu',
    'Communication',
    'Events',
    'SparkAI',
    'Profile',
  ];

  static const _accents = <Color>[
    Color(0xFF0B1F4D),
    Color(0xFF126B66),
    Color(0xFF755326),
    Color(0xFF6B4FD3),
    Color(0xFF9B4E37),
  ];

  void _select(int index) {
    if (index == currentIndex) {
      return;
    }
    setState(() => currentIndex = index);
  }

  void _notifications() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const StudentNotificationsScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _accents[currentIndex];
    final navigationTheme = theme.copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: accent),
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.white,
        foregroundColor: accent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        title: Text(
          _titles[currentIndex],
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: accent, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none),
            onPressed: _notifications,
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => LogoutHelper.showLogoutDialog(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      // Keep the existing single-active-page lifecycle. Do not keep five
      // Firestore-heavy screens mounted in an IndexedStack.
      body: _screens[currentIndex],
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE4E7EC))),
        ),
        child: Theme(
          data: navigationTheme,
          child: NavigationBar(
            height: 68,
            backgroundColor: Colors.white,
            elevation: 0,
            indicatorColor: accent.withValues(alpha: 0.13),
            selectedIndex: currentIndex,
            onDestinationSelected: _select,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.chat_bubble_outline_rounded),
                selectedIcon: Icon(Icons.chat_rounded),
                label: 'Chat',
              ),
              NavigationDestination(
                icon: Icon(Icons.event_outlined),
                selectedIcon: Icon(Icons.event),
                label: 'Events',
              ),
              NavigationDestination(
                icon: Icon(Icons.auto_awesome_outlined),
                selectedIcon: Icon(Icons.auto_awesome),
                label: 'SparkAI',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
