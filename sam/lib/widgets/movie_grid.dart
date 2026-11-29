// 영화 포스터 2열 그리드 위젯 (아래에 더 보기 footer를 붙일 수 있음)
import 'package:flutter/material.dart';

import '../data/models/tmdb_movie_dto.dart';
import '../theme/app_theme.dart';
import 'movie_poster_card.dart';

class MovieGrid extends StatelessWidget {
  const MovieGrid({super.key, required this.movies, this.footer});

  final List<TmdbMovieDto> movies;
  // 카드 아래에 이어서 스크롤되는 위젯 (MoviePageFooter)
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final margin = AppSpacing.screenMargin(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = AppSpacing.md;
        final itemWidth = (constraints.maxWidth - margin * 2 - spacing) / 2;

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(margin, 0, margin, AppSpacing.lg),
              sliver: SliverGrid.builder(
                itemCount: movies.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: spacing,
                  mainAxisSpacing: AppSpacing.lg,
                  // 포스터(2:3) 높이 + 제목·부가정보 높이
                  mainAxisExtent: itemWidth * 3 / 2 + 64,
                ),
                itemBuilder: (context, index) =>
                    MoviePosterCard(movie: movies[index].toMovie()),
              ),
            ),
            if (footer != null)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(margin, 0, margin, AppSpacing.xl),
                sliver: SliverToBoxAdapter(child: footer),
              ),
          ],
        );
      },
    );
  }
}
