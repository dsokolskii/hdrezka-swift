import Foundation

enum DataFetchPhase<T> {
    
    case fetching
    case success(T)
    case fetchingNextPage(T)
    case failure(Error)
    
    var value: T? {
        if case .success(let value) = self {
            value
        } else if case .fetchingNextPage(let value) = self {
            value
        } else {
            nil
        }
    }

    /// Оверлей загрузки, ошибки или пустого результата перекрывает контент.
    func isBlockingOverlayPresented(isEmpty: (T) -> Bool) -> Bool {
        switch self {
        case .fetching, .failure:
            true
        case .success(let value):
            isEmpty(value)
        case .fetchingNextPage:
            false
        }
    }
}
