import importlib.machinery
import importlib.util
import os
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


if __name__ == "__main__":
    unittest.main()
