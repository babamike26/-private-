import unittest

from check_log import check

S = "2026-12-17T06:57:10.431Z,769.431458,1a44,6,"


def levels(lines, kind="auto", ignore=()):
    kind, findings, ignored = check(lines, kind, ignore)
    return kind, [(f.level, f.text) for f in findings], ignored


class StudioLog(unittest.TestCase):
    def test_script_error_fails_with_stack(self):
        kind, found, _ = levels(
            [
                S + "Error [FLog::CreatorError] ServerScriptService.GameLoop:26: attempt to index nil with 'Parent'",
                S + "Info [FLog::CreatorOutput] Info: Stack Begin",
                S + "Info [FLog::CreatorOutput] Info: Script 'ServerScriptService.GameLoop', Line 26",
                S + "Info [FLog::CreatorOutput] Info: Stack End",
            ]
        )
        self.assertEqual(kind, "studio")
        self.assertEqual(found, [("error", "ServerScriptService.GameLoop:26: attempt to index nil with 'Parent'")])

    def test_engine_noise_is_skipped(self):
        _, found, ignored = levels(
            [
                S + "Error [FLog::CreatorError] Error: MeshContentProvider failed to process https://x because 'could not fetch'",
                S + "Error [FLog::CreatorError] Error: Failed to load plugin permissions from cloud: {}",
                S + "Warning [FLog::CreatorWarning] Warning: Failed to apply StyleRule property 'CornerRadius'",
                S + "Info [FLog::CreatorOutput] Round 2 started",
            ]
        )
        self.assertEqual(found, [])
        self.assertEqual(ignored, 3)

    def test_own_infinite_yield_is_a_warning(self):
        _, found, _ = levels(
            [S + "Warning [FLog::CreatorWarning] Warning: Infinite yield possible on 'ReplicatedStorage:WaitForChild(\"AdminRemote\")'"]
        )
        self.assertEqual([lvl for lvl, _ in found], ["warning"])

    def test_any_creator_error_fails(self):
        _, found, _ = levels([S + "Error [FLog::CreatorError] Round setup broke"])
        self.assertEqual(found, [("error", "Round setup broke")])

    def test_other_cloud_errors_still_fail(self):
        _, found, _ = levels([S + "Error [FLog::CreatorError] Error: Failed to save data from cloud: timeout"])
        self.assertEqual([lvl for lvl, _ in found], ["error"])

    def test_extra_ignore(self):
        _, found, _ = levels([S + "Error [FLog::CreatorError] Error: Failed to load sound 5"], ignore=["load sound"])
        self.assertEqual(found, [])


class McpConsole(unittest.TestCase):
    def test_plain_lines(self):
        kind, found, _ = levels(
            [
                "12:01:02.345  Round 3 started",
                "12:01:03.000  ServerStorage.MiniGames.NavalBattle.Ship:88: attempt to perform arithmetic on nil",
                "[Warning] Infinite yield possible on 'Workspace:WaitForChild(\"Lobby\")'",
                "Requested module experienced an error while loading",
            ]
        )
        self.assertEqual(kind, "text")
        self.assertEqual([lvl for lvl, _ in found], ["error", "warning", "error"])

    def test_not_a_valid_member(self):
        _, found, _ = levels(['Lobby is not a valid member of Workspace "Workspace"'])
        self.assertEqual([lvl for lvl, _ in found], ["error"])

    def test_print_with_colon_number_is_not_an_error(self):
        _, found, _ = levels(["Score 2:3: blue wins", "Info: 12:30: break"])
        self.assertEqual(found, [])


class LuneOutput(unittest.TestCase):
    def test_clean_run(self):
        kind, found, _ = levels(["PASS  tests/a.spec.luau: x", "", "1 passed, 0 failed, 1 total"])
        self.assertEqual((kind, found), ("lune", []))

    def test_fail_counts_once(self):
        _, found, _ = levels(
            [
                "FAIL  tests/a.spec.luau: x",
                "      tests/a.spec.luau:12: expected 1, got 2",
                "",
                "0 passed, 1 failed, 1 total",
            ]
        )
        self.assertEqual([lvl for lvl, _ in found], ["error"])

    def test_error_in_spawned_thread(self):
        _, found, _ = levels(
            [
                "PASS  tests/a.spec.luau: x",
                "src/shared/Foo.luau:3: late boom",
                "[Stack Begin]",
                "    Script 'src/shared/Foo.luau', Line 3",
                "[Stack End]",
                "",
                "1 passed, 0 failed, 1 total",
            ]
        )
        self.assertEqual(found, [("error", "src/shared/Foo.luau:3: late boom")])

    def test_missing_summary_fails(self):
        _, found, _ = levels(["PASS  tests/a.spec.luau: x"], kind="lune")
        self.assertEqual([lvl for lvl, _ in found], ["error"])

    def test_failed_summary_without_fail_lines(self):
        _, found, _ = levels(["PASS  tests/a.spec.luau: x", "", "1 passed, 2 failed, 3 total"])
        self.assertEqual(found, [("error", "summary says 2 failed")])

    def test_zero_tests_fails(self):
        _, found, _ = levels(["0 passed, 0 failed, 0 total"])
        self.assertEqual([lvl for lvl, _ in found], ["error"])


if __name__ == "__main__":
    unittest.main()
