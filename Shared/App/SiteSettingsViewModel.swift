import Foundation
import Observation

@MainActor
@Observable
final class SiteSettingsViewModel {
    var mirror = ConstantsApi.host
    private(set) var statusMessage: String?

    func saveMirror(onChange: () -> Void) {
        guard let normalizedHost = ConstantsApi.normalizedHost(from: mirror) else {
            statusMessage = "Введите корректный домен зеркала"
            return
        }

        let previousHost = ConstantsApi.host
        ConstantsApi.setHost(normalizedHost)
        mirror = normalizedHost
        if previousHost != normalizedHost {
            statusMessage = "Зеркало сохранено"
            onChange()
        } else {
            statusMessage = "Это зеркало уже используется"
        }
    }

    func resetMirror(onChange: () -> Void) {
        let previousHost = ConstantsApi.host
        ConstantsApi.resetHost()
        mirror = ConstantsApi.defaultHost
        if previousHost != ConstantsApi.defaultHost {
            statusMessage = "Зеркало сброшено"
            onChange()
        } else {
            statusMessage = "Используется зеркало по умолчанию"
        }
    }
}
