import 'package:hydrated_bloc/hydrated_bloc.dart';

/// The bookshelf tab shown, kept so that the app opens on it again
class BooksTabIndexCubit extends HydratedCubit<int> {
  BooksTabIndexCubit() : super(0);

  void setTabIndex(int index) => emit(index);

  @override
  int fromJson(Map<String, dynamic> json) => json['books_tab_index'] is int
      ? (json['books_tab_index'] as int).clamp(0, 3)
      : 0;

  @override
  Map<String, dynamic>? toJson(int state) => {'books_tab_index': state};
}
