import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether what friends have is seen as a list, with all its words, or as
/// a wall of covers. One choice for books and works, and for every friend.
class FriendLayout {
  static const _key = 'friend_layout_list';

  static final list = ValueNotifier(false);

  static Future<void> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getBool(_key);
      if (saved != null) list.value = saved;
    } catch (_) {
      // covers, as before it was chosen
    }
  }

  static Future<void> set(bool value) async {
    list.value = value;
    await (await SharedPreferences.getInstance()).setBool(_key, value);
  }
}

/// Shows the other of the two
class FriendLayoutButton extends StatelessWidget {
  const FriendLayoutButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: FriendLayout.list,
        builder: (context, list, _) => IconButton(
          tooltip:
              (list ? LocaleKeys.show_as_covers : LocaleKeys.show_as_list).tr(),
          icon: Icon(list ? Icons.grid_view_rounded : Icons.view_list_rounded),
          onPressed: () => FriendLayout.set(!list),
        ),
      );
}
