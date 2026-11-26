import '../entities/library.dart';

abstract interface class LibraryRepository {
  Future<LibraryPage> library(LibraryQuery query);
  Future<ReviewHistoryPage> history(LibraryQuery query);
  Future<FavoriteState> setFavorite(String cardId, FavoriteCommand command);
}
