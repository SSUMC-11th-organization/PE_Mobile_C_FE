// 영화 상세 화면 구현
import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/models/movie.dart';
import '../data/models/rating_dto.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../theme/app_theme.dart';
import '../view_models/favorite_detail_view_model.dart';
import '../view_models/movie_detail_view_model.dart';
import '../view_models/sign_up_view_model.dart' show SubmitStatus;
import '../widgets/common_app_bar.dart';
import '../widgets/favorite_button.dart';
import '../widgets/movie_poster_image.dart';
import '../widgets/rating_dialog.dart';

const _averageRating = 4.5;

// MovieDetailLoader가 영화를 준비한 뒤 MovieDetailViewModel과 함께 표시합니다.
class MovieDetailScreen extends StatefulWidget {
  const MovieDetailScreen({super.key});

  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  // 화면이 처음 만들어질 때 서버의 즐겨찾기 여부를 한 번 조회합니다.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<FavoriteDetailViewModel>().load();
    });
  }

  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final movie = context.read<MovieDetailViewModel>().movie;

    return Scaffold(
      appBar: CommonAppBar(
        title: 'Cinema Archive',
        centerTitle: true,
        onBack: () => _goBack(context),
        actions: [
          IconButton(
            onPressed: () {},
            icon: SvgPicture.asset(
              'assets/icons/share.svg',
              width: 24,
              height: 24,
              colorFilter: const ColorFilter.mode(
                AppColors.violet,
                BlendMode.srcIn,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: MoviePosterImage(movie: movie),
          ),
          _MovieInfo(movie: movie),
        ],
      ),
      bottomNavigationBar: const _BottomActions(),
    );
  }
}

class _MovieInfo extends StatelessWidget {
  const _MovieInfo({required this.movie});

  final Movie movie;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.screenMargin(context),
        vertical: AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(movie.title, style: AppTextStyles.headlineLarge),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      movie.year == null
                          ? movie.genre
                          : '${movie.year} • ${movie.genre}',
                      style: AppTextStyles.bodySmall,
                    ),
                  ],
                ),
              ),
              const FavoriteButton(),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              RatingBarIndicator(
                rating: _averageRating,
                itemCount: 5,
                itemSize: 20,
                itemBuilder: (context, _) =>
                    const Icon(Icons.star, color: AppColors.violet),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                _averageRating.toStringAsFixed(1),
                style: AppTextStyles.bodyMedium.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const _MyRatingCard(),
          const SizedBox(height: AppSpacing.md),
          Chip(
            label: Text(movie.genre),
            backgroundColor: colors.onSurface.withValues(alpha: 0.08),
            side: BorderSide.none,
            shape: const StadiumBorder(),
            labelStyle: const TextStyle(
              color: AppColors.black,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// 등록 응답(result)으로 받은 내 평점을 보여 주는 카드
class _MyRatingCard extends StatelessWidget {
  const _MyRatingCard();

  @override
  Widget build(BuildContext context) {
    final rating = context.select<MovieDetailViewModel, RatingDto?>(
      (viewModel) => viewModel.myRating,
    );
    if (rating == null) return const SizedBox.shrink();

    final comment = rating.comment;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.violet.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '내 평점 ${rating.score}점',
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.violet,
            ),
          ),
          if (comment != null && comment.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(comment, style: AppTextStyles.bodySmall),
          ],
        ],
      ),
    );
  }
}

class _BottomActions extends StatefulWidget {
  const _BottomActions();

  @override
  State<_BottomActions> createState() => _BottomActionsState();
}

class _BottomActionsState extends State<_BottomActions> {
  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openRatingDialog() async {
    final viewModel = context.read<MovieDetailViewModel>();
    // 로그인 전에는 Dialog를 열지 않고 안내만 합니다.
    if (!viewModel.isSignedIn) {
      _showSnackBar('로그인이 필요해요.');
      return;
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => RatingDialog(
        onSubmit: (score, comment) async {
          await viewModel.createRating(score: score, comment: comment);
          // 실패하면 던져서 Dialog가 열린 채로 에러 문구를 보여 주게 합니다.
          if (viewModel.submitStatus != SubmitStatus.success) {
            final message = viewModel.submitMessage ?? '평점을 등록하지 못했어요.';
            if (mounted) _showSnackBar(message);
            throw StateError(message);
          }
        },
      ),
    );
    if (saved != true || !mounted) return;
    // 서버가 돌려준 result의 점수로 안내합니다.
    final created = viewModel.myRating;
    if (created != null) _showSnackBar('${created.score}점을 남겼어요');
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: AppColors.gray.withValues(alpha: 0.3)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.screenMargin(context),
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _openRatingDialog,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.violet,
                      foregroundColor: AppColors.white,
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.rate_review_outlined, size: 20),
                    label: const Text('평점 남기기'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
