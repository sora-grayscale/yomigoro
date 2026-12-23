import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/friends_screen/friend_actions.dart';
import 'package:openreads/ui/friends_screen/friend_book_jacket.dart';
import 'package:openreads/ui/friends_screen/friend_books.dart';

/// The books friends liked that I don't have, under those I want
class FriendRecommendationsCard extends StatelessWidget {
  const FriendRecommendationsCard({super.key, required this.library});

  final List<Book> library;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FriendsCubit, FriendsState>(
      builder: (context, state) {
        final recommendations = recommendationsFor(
          state.friendCards,
          library,
          hidden: state.hidden,
        );
        if (recommendations.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  LocaleKeys.friends_recommendations.tr(),
                  style: DiaryText(context).title,
                ),
              ),
              RecommendationRow(
                recommendations: recommendations,
                covers: LibraryCovers(library),
                named: true,
                onOpen: (recommendation) => showFriendBook(
                  context,
                  name: recommendation.from.join('・'),
                  book: recommendation.book,
                  library: library,
                  recommendation: recommendation,
                  onAdd: (book) => addFriendBookToWanted(context, book),
                  onHide: (recommendation) =>
                      context.read<FriendsCubit>().hide(recommendation.keys),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
