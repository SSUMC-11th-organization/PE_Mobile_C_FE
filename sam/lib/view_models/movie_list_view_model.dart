// 영화 목록 화면의 장르 상태 (Genre API로 Chip 구성, 선택한 장르)
//
// 9주차부터 영화 목록은 PagedMoviesViewModel이 page 단위로 불러와요.
// 5주차의 "30개를 한 번에 모으기(fetchUpToThirtyMovies)"는 더 보기 방식으로 대체했어요.
import 'package:flutter/foundation.dart';

import '../core/utils/safe_notify.dart';
import '../data/models/tmdb_movie_dto.dart';
import '../data/services/tmdb_movie_service.dart';

class MovieListViewModel extends ChangeNotifier with SafeNotify {
  MovieListViewModel(this._service);
  final TmdbMovieService _service;

  List<TmdbGenreDto> genres = const [];
  // null이면 '전체'
  int? selectedGenreId;

  Future<void> loadGenres() async {
    try {
      genres = await _service.fetchGenres();
    } catch (_) {
      // 장르를 못 받으면 Chip 없이 전체 목록만 보여 줘요.
      genres = const [];
    }
    notifyIfAlive();
  }

  // 선택이 바뀌었으면 true (호출한 쪽에서 목록을 page 1부터 다시 불러와요)
  bool selectGenre(int? genreId) {
    if (genreId == selectedGenreId) return false;
    selectedGenreId = genreId;
    notifyIfAlive();
    return true;
  }
}
