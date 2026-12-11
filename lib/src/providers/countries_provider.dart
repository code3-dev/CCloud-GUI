import 'package:flutter/material.dart';
import '../models/country.dart';
import '../models/poster.dart';
import '../models/media_item.dart';
import '../repositories/countries_repository.dart';

class CountriesProvider with ChangeNotifier {
  final CountriesRepository _repository = CountriesRepository();

  List<CountryModel> _countries = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<CountryModel> get countries => _countries;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> loadCountries() async {
    if (_isLoading) return;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _countries = await _repository.getCountries();
    } catch (e) {
      _errorMessage = e.toString();
      _countries = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}

class CountryMediaProvider with ChangeNotifier {
  final CountriesRepository _repository = CountriesRepository();

  List<Poster> _mediaItems = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _errorMessage;
  String? _loadMoreError;
  FilterType _currentFilter = FilterType.defaultFilter;
  int _currentPage = 0;
  bool _hasMore = true;
  int? _currentCountryId;

  List<Poster> get mediaItems => _mediaItems;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  String? get errorMessage => _errorMessage;
  String? get loadMoreError => _loadMoreError;
  FilterType get currentFilter => _currentFilter;
  bool get hasMore => _hasMore;
  int? get currentCountryId => _currentCountryId;

  /// Load the first page for a country (or reload it).
  Future<void> loadMediaByCountry(
    int countryId, {
    FilterType? filterType,
  }) async {
    if (_isLoading) return;

    _isLoading = true;
    _errorMessage = null;
    _loadMoreError = null;
    _mediaItems = [];
    _currentPage = 0;
    _hasMore = true;
    _currentCountryId = countryId;
    if (filterType != null) {
      _currentFilter = filterType;
    }
    notifyListeners();

    try {
      final posters = await _repository.getPostersByCountry(
        countryId,
        page: _currentPage,
        filterType: _currentFilter,
      );
      _mediaItems = posters;
      if (posters.isEmpty) {
        _hasMore = false;
      } else {
        _currentPage++;
        // Continue loading while the first pages leave the list
        // shorter than the viewport, so the scroll listener can fire.
        while (posters.length < 30) {
          final next = await _repository.getPostersByCountry(
            countryId,
            page: _currentPage,
            filterType: _currentFilter,
          );
          if (next.isEmpty) {
            _hasMore = false;
            break;
          }
          final existingIds = _mediaItems.map((p) => p.id).toSet();
          _mediaItems.addAll(
            next.where((p) => !existingIds.contains(p.id)),
          );
          _currentPage++;
          if (_mediaItems.length >= 30) break;
        }
      }
    } catch (e) {
      _errorMessage = e.toString();
      _mediaItems = [];
      _hasMore = false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load the next page for the current country, if any.
  ///
  /// On error the current page is kept, [_hasMore] is set to false and
  /// [_loadMoreError] is set. This stops automatic retries.
  /// Call [retryLoadMore] to try the same page again.
  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !_hasMore) return;
    if (_loadMoreError != null) return;
    final countryId = _currentCountryId;
    if (countryId == null) return;

    _isLoadingMore = true;
    notifyListeners();

    try {
      final posters = await _repository.getPostersByCountry(
        countryId,
        page: _currentPage,
        filterType: _currentFilter,
      );
      if (posters.isEmpty) {
        _hasMore = false;
      } else {
        // Guard against duplicates if the API repeats items.
        final existingIds = _mediaItems.map((p) => p.id).toSet();
        _mediaItems.addAll(
          posters.where((p) => !existingIds.contains(p.id)),
        );
        _currentPage++;
      }
    } catch (e) {
      _loadMoreError = e.toString();
      _hasMore = false;
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  /// Retry the page that failed in [loadMore].
  Future<void> retryLoadMore() async {
    if (_loadMoreError == null) return;
    _loadMoreError = null;
    _hasMore = true;
    await loadMore();
  }
}
