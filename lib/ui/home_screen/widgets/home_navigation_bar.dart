import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/welcome_bloc/welcome_bloc.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';

class HomeNavigationBar extends StatefulWidget {
  const HomeNavigationBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final Function(int) onTap;

  @override
  State<HomeNavigationBar> createState() => _HomeNavigationBarState();
}

class _HomeNavigationBarState extends State<HomeNavigationBar> {
  // List<NavigationDestination> _addHubDestination(bool useHub) {
  //   return useHub
  //       ? [
  //           const NavigationDestination(
  //             icon: FaIcon(FontAwesomeIcons.users),
  //             label: 'Hub',
  //           ),
  //         ]
  //       : [];
  // }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WelcomeBloc, WelcomeState>(builder: (context, state) {
      // final useHub = state is HideWelcomeState ? state.useHub : false;
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
              width: 0.5,
            ),
          ),
        ),
        child: NavigationBar(
          onDestinationSelected: (int index) {
            widget.onTap(index);
          },
          selectedIndex: widget.currentIndex,
          destinations: <Widget>[
            NavigationDestination(
              icon: const Icon(Icons.auto_stories_outlined),
              selectedIcon: const Icon(Icons.auto_stories_rounded),
              label: LocaleKeys.bookshelf.tr(),
            ),
            NavigationDestination(
              icon: const Icon(Icons.movie_outlined),
              selectedIcon: const Icon(Icons.movie_rounded),
              label: LocaleKeys.diary.tr(),
            ),
            NavigationDestination(
              icon: const _FriendsIcon(),
              selectedIcon: const Icon(Icons.group_rounded),
              label: LocaleKeys.friends.tr(),
            ),
            NavigationDestination(
              icon: const Icon(Icons.insights_outlined),
              selectedIcon: const Icon(Icons.insights_rounded),
              label: LocaleKeys.statistics.tr(),
            ),
            // ..._addHubDestination(useHub),
          ],
        ),
      );
    });
  }
}

/// With a dot, and no number, while friends have something new
class _FriendsIcon extends StatelessWidget {
  const _FriendsIcon();

  @override
  Widget build(BuildContext context) {
    final news = context.select((FriendsCubit cubit) => cubit.state
        .news(friendEvents(cubit.state.friendCards, DateTime.now()))
        .isNotEmpty);
    return Badge(
      isLabelVisible: news,
      backgroundColor: Theme.of(context).colorScheme.primary,
      child: Icon(
        Icons.group_outlined,
        semanticLabel: news ? LocaleKeys.friends_news.tr() : null,
      ),
    );
  }
}
