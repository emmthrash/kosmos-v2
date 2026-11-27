import 'package:flutter/material.dart';

import 'data/store.dart';
import 'ui/areas_screen.dart';
import 'ui/history_screen.dart';
import 'ui/task_editor.dart';
import 'ui/theme.dart';
import 'ui/today_screen.dart';

class KosmosApp extends StatelessWidget {
  const KosmosApp({super.key, required this.store});

  final KosmosStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KOSMOS',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: HomeShell(store: store),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store});

  final KosmosStore store;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;

    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _index,
          children: [
            TodayScreen(store: store),
            AreasScreen(store: store),
            HistoryScreen(store: store),
          ],
        ),
      ),
      floatingActionButton: _index == 2
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showTaskEditor(context, store),
              icon: const Icon(Icons.add),
              label: const Text('New'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.bolt_outlined),
            selectedIcon: Icon(Icons.bolt),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view),
            label: 'Areas',
          ),
          NavigationDestination(
            icon: Icon(Icons.history),
            label: 'History',
          ),
        ],
      ),
    );
  }
}
