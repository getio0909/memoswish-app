import '../../domain/entities/library.dart';
import '../../domain/repositories/library.dart';
import 'memoswish_api.dart';

class ApiLibraryRepository implements LibraryRepository {
  ApiLibraryRepository(this.api);
  final MemoswishApi api;
  @override
  Future<LibraryPage> library(LibraryQuery query) => api.library(query);
  @override
  Future<ReviewHistoryPage> history(LibraryQuery query) => api.reviewHistory(query);
  @override
  Future<FavoriteState> setFavorite(String cardId, FavoriteCommand command) => api.setFavorite(cardId, command);
}
