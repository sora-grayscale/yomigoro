import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';

/// The tab of the shelf shown, kept so that the app opens on it again. It's
/// the tab and not its place, which changes as tabs are moved and hidden.
class BooksTabIndexCubit extends HydratedCubit<ShelfTab> {
  BooksTabIndexCubit() : super(ShelfTab.read);

  void setTab(ShelfTab tab) => emit(tab);

  @override
  ShelfTab fromJson(Map<String, dynamic> json) {
    for (final tab in ShelfTab.values) {
      if (tab.name == json['shelf_tab']) return tab;
    }
    return ShelfTab.read;
  }

  @override
  Map<String, dynamic>? toJson(ShelfTab state) => {'shelf_tab': state.name};
}
