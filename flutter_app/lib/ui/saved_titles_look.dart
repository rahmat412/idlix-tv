import 'package:material_ui/material_ui.dart';

import '../core/repository/my_list.dart';
import '../l10n/strings.dart';

/// What the buttons and rows of a list show.
extension SavedTitlesLook on SavedTitles {
  bool get _hearts => this is Favourites;

  String get title => _hearts ? S.current.favourites : S.current.myList;

  IconData icon({required bool saved}) => _hearts
      ? (saved ? Icons.favorite : Icons.favorite_border)
      : (saved ? Icons.check : Icons.add);

  String label({required bool saved}) => _hearts
      ? (saved ? S.current.inFavourites : S.current.favourite)
      : (saved ? S.current.inMyList : S.current.myList);

  /// Fits under an icon on a narrow phone.
  String shortLabel({required bool saved}) =>
      _hearts ? S.current.favourite : label(saved: saved);

  String get notChangedTitle =>
      _hearts ? S.current.favouritesNotChangedTitle : S.current.myListNotChangedTitle;

  String notChanged(MyListFailure failure) => _hearts
      ? S.current.favouritesNotChanged(failure.limit)
      : S.current.myListNotChanged(failure.limit);
}
