import importlib.machinery
import importlib.util
import os
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
LOADER = importlib.machinery.SourceFileLoader("nx2a_install", os.path.join(HERE, "..", "local", "nx2a-install"))
SPEC = importlib.util.spec_from_loader(LOADER.name, LOADER)
TOOL = importlib.util.module_from_spec(SPEC)
LOADER.exec_module(TOOL)

CLUBHOUSE, BOTW, ACNH = "010047700D540000", "01007EF00011E000", "01006F8002326000"


class GameSetFromTheDevice(unittest.TestCase):
    def test_a_game_counts_while_its_data_is_on_the_device(self):
        paths = [
            CLUBHOUSE, CLUBHOUSE + "/romfs.img", CLUBHOUSE + "/save", CLUBHOUSE + "/save/TblSaveData",
            BOTW.lower() + "/Game.IMG.nxpart.0001.0034",
            ACNH, ACNH + "/save", ACNH + "/save-backups/x/save/a.img.bak", ACNH + "/env.txt",
            "0100000000010000/romfs/data/file.bin",
            "notatitle/romfs.img",
        ]
        self.assertEqual(TOOL.games_in(paths), sorted([CLUBHOUSE, BOTW, "0100000000010000"]),
                         "a deleted game keeps only its saves and is not in the set")

    def test_games_named_on_the_command_line_win_over_the_device(self):
        real = TOOL.device_games
        self.addCleanup(setattr, TOOL, "device_games", real)
        TOOL.device_games = lambda d: [CLUBHOUSE]
        self.assertEqual(TOOL.game_set(None, [ACNH, CLUBHOUSE, ACNH]), sorted([ACNH, CLUBHOUSE]))
        self.assertEqual(TOOL.game_set(None, []), [CLUBHOUSE])
        TOOL.device_games = lambda d: []
        self.assertEqual(TOOL.game_set(None, None), [], "no data on the device: the caller asks or skips")


class SystemData(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp()
        self.addCleanup(__import__("shutil").rmtree, self.root)
        for name, value in (("HASHES", "hashes.json"), ("PUSHED", "pushed.json")):
            self.addCleanup(setattr, TOOL, name, getattr(TOOL, name))
            setattr(TOOL, name, os.path.join(self.root, value))
        self.system = os.path.join(self.root, "system")
        self.write("sysdata/0100000000000802/ShapeHigh.dat", b"shape")
        self.write("sysdata/0100000000000802/NXTextureLowSRGB.dat", b"texture")
        self.write("sysdata/.DS_Store", b"x")
        self.write("save/8000000000000030/data.bin", b"miis")
        self.sent = []
        real = TOOL.Transfer.copy
        self.addCleanup(setattr, TOOL.Transfer, "copy", real)
        TOOL.Transfer.copy = lambda transfer, source, dest, length, what="": self.sent.append((os.path.relpath(source, self.system), dest))

    def write(self, relative, data):
        path = os.path.join(self.system, relative)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(data)

    def test_each_system_data_folder_goes_once_and_again_only_when_its_bytes_change(self):
        device = TOOL.Device("UDID-1", "Phone", "iPhone", "paired", "wired")
        parts = TOOL.system_parts(self.system)
        self.assertEqual([p.name for p in parts], ["sysdata/0100000000000802", "save/8000000000000030"])
        self.assertEqual(TOOL.copy_system(device, parts), "system data 2 copied, 0 unchanged")
        self.assertEqual(self.sent, [("sysdata/0100000000000802", "Documents/system/sysdata/0100000000000802"),
                                     ("save/8000000000000030", "Documents/system/save/8000000000000030")])
        self.assertEqual(TOOL.copy_system(device, TOOL.system_parts(self.system)), "system data 0 copied, 2 unchanged")
        self.write("sysdata/0100000000000802/ShapeHigh.dat", b"shape, newer firmware")
        self.assertEqual(TOOL.copy_system(device, TOOL.system_parts(self.system)), "system data 1 copied, 1 unchanged")
        other = TOOL.Device("UDID-2", "Tablet", "iPad", "paired", "wireless")
        self.assertEqual(TOOL.copy_system(other, TOOL.system_parts(self.system)), "system data 2 copied, 0 unchanged")

    def test_no_system_folder_sends_nothing(self):
        self.assertEqual(TOOL.system_parts(os.path.join(self.root, "missing")), [])


class Signing(unittest.TestCase):
    def test_the_container_comes_from_the_profile_not_a_wildcard(self):
        container = "iCloud.io.github.lumysia.nx2apple-online"
        self.assertEqual(TOOL.icloud_container({"Entitlements": {"com.apple.developer.ubiquity-container-identifiers": [container]}}), container)
        self.assertEqual(TOOL.icloud_container({"Entitlements": {"com.apple.developer.ubiquity-container-identifiers": ["TEAM.*"]}}), "")
        self.assertEqual(TOOL.icloud_container({"Entitlements": {}}), "", "a profile without iCloud builds the app without it")

    def test_a_list_entitlement_is_allowed_when_the_profile_lists_every_value(self):
        import plistlib
        work = tempfile.mkdtemp()
        self.addCleanup(__import__("shutil").rmtree, work)
        gen = os.path.join(work, "Gen")
        os.makedirs(gen)
        container = "iCloud.io.github.lumysia.nx2apple-online"
        with open(os.path.join(gen, "DmShell.entitlements"), "wb") as f:
            plistlib.dump({"com.apple.developer.ubiquity-container-identifiers": [container],
                           "com.apple.developer.icloud-services": ["CloudDocuments"]}, f)
        self.addCleanup(setattr, TOOL, "PROJECT_DIR", TOOL.PROJECT_DIR)
        TOOL.PROJECT_DIR = work
        signer = TOOL.Signer.__new__(TOOL.Signer)
        signer.profile = {"TeamIdentifier": ["TEAM"], "Entitlements": {
            "application-identifier": "TEAM." + TOOL.BUNDLE, "com.apple.developer.team-identifier": "TEAM", "get-task-allow": True,
            "com.apple.developer.ubiquity-container-identifiers": [container, "iCloud.other"], "com.apple.developer.icloud-services": "*"}}
        self.assertIn("com.apple.developer.icloud-services", signer.entitlements())
        signer.profile["Entitlements"]["com.apple.developer.ubiquity-container-identifiers"] = ["iCloud.other"]
        with self.assertRaises(TOOL.Failed):
            signer.entitlements()


if __name__ == "__main__":
    unittest.main()
