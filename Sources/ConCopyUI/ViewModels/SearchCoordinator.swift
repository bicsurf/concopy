import Foundation
import ConCopyCore

/// Coordinates search query debouncing, filtering parameters, and asynchronous database queries.
@MainActor
public final class SearchCoordinator: ObservableObject {
    @Published public var searchQuery: String = ""
    @Published public var selectedListId: UUID? = nil
    @Published public var isFavoritesOnly: Bool = false
    @Published public var selectedTypeFilter: ClipTypeFilter = .all
    @Published public var currentSortMode: ClipSortMode = .updatedAtDesc
    @Published public var visibleLimit: Int = 100

    private var searchTask: Task<Void, Never>?
    private(set) var currentSearchVersion: UInt64 = 0

    public init(
        searchQuery: String = "",
        selectedListId: UUID? = nil,
        isFavoritesOnly: Bool = false,
        selectedTypeFilter: ClipTypeFilter = .all,
        currentSortMode: ClipSortMode = .updatedAtDesc,
        visibleLimit: Int = 100
    ) {
        self.searchQuery = searchQuery
        self.selectedListId = selectedListId
        self.isFavoritesOnly = isFavoritesOnly
        self.selectedTypeFilter = selectedTypeFilter
        self.currentSortMode = currentSortMode
        self.visibleLimit = visibleLimit
    }

    public func cancel() {
        searchTask?.cancel()
    }

    public func executeSearch(
        databaseManager: DatabaseManager,
        revealingClipId: UUID? = nil,
        onSuccess: @escaping @MainActor ([ClipRecord], Bool, UInt64) -> Void,
        onFailure: @escaping @MainActor (Error, UInt64) -> Void
    ) {
        searchTask?.cancel()
        currentSearchVersion &+= 1
        let version = currentSearchVersion
        let query = searchQuery
        let listID = selectedListId
        let favorites = isFavoritesOnly
        let typeFilter = selectedTypeFilter
        let mode = currentSortMode
        let limit = visibleLimit

        searchTask = Task { [weak self] in
            do {
                if !query.isEmpty {
                    try await Task.sleep(nanoseconds: 40_000_000)
                }
                let queryTask = Task.detached(priority: .userInitiated) {
                    var loadedLimit = max(1, limit)
                    while true {
                        try Task.checkCancellation()
                        let result = try databaseManager.searchClips(
                            query: query,
                            listId: listID,
                            primaryTypes: typeFilter.matchingPrimaryTypes,
                            favoritesOnly: favorites,
                            sortMode: mode,
                            limit: loadedLimit + 1
                        )
                        // A hidden-panel acquisition can push the saved selection onto another page.
                        guard let revealingClipId,
                            !result.prefix(loadedLimit).contains(where: { $0.id == revealingClipId }),
                            result.count > loadedLimit else {
                            return (result, loadedLimit)
                        }
                        loadedLimit *= 2
                    }
                }
                let (result, loadedLimit) = try await withTaskCancellationHandler {
                    try await queryTask.value
                } onCancel: {
                    queryTask.cancel()
                }

                guard !Task.isCancelled, let self, self.currentSearchVersion == version else { return }
                self.visibleLimit = loadedLimit
                let fetched = Array(result.prefix(loadedLimit))
                let hasMore = result.count > loadedLimit
                onSuccess(fetched, hasMore, version)
            } catch {
                guard !Task.isCancelled, let self, self.currentSearchVersion == version else { return }
                onFailure(error, version)
            }
        }
    }
}
