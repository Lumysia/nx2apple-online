import NXCore
import OnlineKit

package enum CloudSaveDefault {
    package static func install() {
        SaveLocations.standardCloudFolder = { CloudSaveContainer.macFolder() }
    }
}
