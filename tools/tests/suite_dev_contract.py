"""Development checks must select real Core 8 hosts and surface omitted coverage."""
from argparse import Namespace
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import run_suite_tests as runner
import suite_dev as dev


class DevelopmentTools(unittest.TestCase):
    def test_122_selection(self):
        name = "suite_nameplates_122_ptr_contract.lua"
        excluded = set()
        self.assertEqual([case for case, _ in dev.jobs(runner, {name}, False, excluded)], [name])
        self.assertFalse(excluded)
        for path in ("MSUF_Suite/Core/Platform.lua", "MSUF_Suite_Bags/GridHold.lua", "MSUF_Suite_Chat/Notices.lua"):
            with self.subTest(path=path):
                _, tests, _ = dev.impacted([path], {})
                self.assertIn("suite_122_module_features_contract.lua", tests)
        self.assertNotIn("suite_122_module_features_contract.lua", dev.impacted(["MSUF_Suite_Chat/Unrelated.lua"], {})[1])

    def test_inventory_and_output(self):
        self.assertFalse(runner.EXTRA.keys() - dev.contracts())
        for name in runner.EXTRA:
            commands = runner.commands(dev.TOOLS / "tests" / name)
            self.assertTrue(commands, name)
            self.assertEqual(len(commands), len(set(map(tuple, commands))), name)
        with redirect_stdout(io.StringIO()) as out:
            command = ["lua", "case", str(dev.ROOT), "Forever"]
            result = Namespace(returncode=0, stdout="PASS stable updates skipped visibility reads\n", stderr="")
            runner.report_case("case", command, result, False)
            self.assertEqual(out.getvalue(), "")
            runner.report_case("case", command, result, True)
            result.stderr = "skipped fixture\nnote: interface check skipped\n"
            runner.report_case("case", command, result, False)
            result.returncode, result.stdout, result.stderr = 1, "detail\n", "error"
            runner.report_case("case", command, result, False)
        self.assertEqual(out.getvalue().splitlines(), [
            "ok   case Forever", "SKIPPED: case Forever skipped fixture", "SKIPPED: case Forever note: interface check skipped",
            "FAIL case Forever", "detail", "error"])

    def test_joint_check_receives_each_integration_result(self):
        result = Namespace(returncode=0, stdout="", stderr="")
        with patch.object(dev, "plan", return_value=([], True, [])), \
                patch.object(dev, "jobs", return_value=[("case", ["lua", "test", "Forever"])]), \
                patch.object(dev.subprocess, "run", return_value=result), redirect_stdout(io.StringIO()) as out:
            self.assertEqual(dev.run_group(runner, "integration"), 0)
        self.assertIn("ok   case Forever", out.getvalue().splitlines())

    def test_full_runner_clears_development_host(self):
        test = dev.TOOLS / "tests/suite_nameplates_profiles_ui_contract.lua"
        with patch.dict(runner.os.environ, MSUF_SUITE_TEST_HOST=str(runner.MSUF_80)), patch.object(runner.subprocess, "run") as run:
            list(runner.run_commands(test))
        self.assertFalse("MSUF_SUITE_TEST_HOST" in run.call_args.kwargs["env"])

    def test_catalog_drives_inspection_for_both_clients(self):
        tocs = dev.manifests()
        for client in dev.CLIENTS:
            modules = dev.catalog(client)
            self.assertTrue(all(spec["addon"] in tocs and (dev.ROOT / spec["catalog"]).is_file()
                                for spec in modules.values()))
            chat = dev.module_info("Chat", modules, tocs)
            self.assertEqual(chat["page"], "suite_chat")
            self.assertIn("MSUF_Suite_Modules", chat["required"])
            self.assertIn("suite_chat_homes_contract.lua", chat["tests"])
            self.assertTrue(any(f.endswith("/ChatHomesData.lua") for f in chat["editor_data"]))
            rows = dev.inspect_setting("msufsuite.chat.hideCombatLogTab", modules)
            self.assertEqual([("chat", "tabs")], [(r["module"], r["section"]) for r in rows["matches"]])
            with self.assertRaises(ValueError):
                dev.inspect_setting("chat.nonexistent_fixture_key", modules)

    def test_integration_and_chat_host_selection(self):
        for scope in ("integration", "chat"):
            names, include_core, _ = dev.plan(scope)
            excluded = set()
            jobs = list(dev.jobs(runner, names, include_core, excluded))
            self.assertFalse(excluded)
            self.assertGreater(len(jobs), 0)
            self.assertEqual(len(jobs), len(set(jobs)))
            for _, command in jobs:
                self.assertNotIn(str(runner.MSUF_70), " ".join(command))
                self.assertNotIn(str(runner.MSUF_LEGACY), " ".join(command))
            if include_core:
                for case in ("client_boot_smoke.lua", "menu_feature_suite_ownership_smoke.lua"):
                    self.assertEqual({cmd[-1] for name, cmd in jobs if name == case}, {"Mainline", "Forever"})
                for case in ("profile_rename", "profile_variants_host", "profile_workbench_host", "host_api_v2"):
                    self.assertEqual([cmd[-1] for name, cmd in jobs if name == "suite_" + case + "_contract.lua"],
                                     [str(runner.MSUF_80)])
        with self.assertRaises(ValueError):
            dev.plan("no_such_module")

    def test_changed_owners_followers_and_shared_fallback(self):
        def spec(name, follows=""):
            return dict(catalog="MSUF_Suite/Core/Catalog/" + name + ".lua", addon="MSUF_Suite_" + name,
                        page="suite_" + name, follows=follows)
        modules = {"chat": spec("Chat"), "a": spec("A", "chat"), "b": spec("B", "a")}
        for source in ("MSUF_Suite_Chat/Deleted.lua", "MSUF_Suite_Options/Pages/Chat/Chat.lua"):
            ids, cases, shared = dev.impacted([source, "MSUF_Suite/Core/Suite.lua"], modules)
            self.assertEqual(ids, set(modules))
            self.assertEqual(shared, {"MSUF_Suite/Core/Suite.lua"})
            self.assertIn("suite_chat_homes_contract.lua", cases)
        with patch.object(dev, "changed_files", return_value=[]):
            with self.assertRaises(ValueError):
                dev.plan("changed")

    def test_quality_signals_are_distinct(self):
        self.assertEqual(dev.dependencies("## Dependencies: A, B\n## OptionalDeps: C\n"), (["A", "B"], ["C"]))
        many = "function A(a,b,c,d,e,f,g,h,i,j,k) end"
        self.assertEqual(list(dev.high_arity("-- " + many + "\nlocal ignored = '" + many + "'\n" + many)),
                         ["3: A has 11 parameters"])
        spec = dict(page="suite_a", follows="a", settings=[["dup"], ["dup"]])
        findings = dev.quality({"retail": {"a": spec}}, {"B": dict(required=["B"])}, [], set())
        for term in ("required TOC cycle", "retail follows cycle", "a.dup"):
            self.assertTrue(any(term in value for value in findings), findings)

    def test_snapshot_preserves_multiplicity_and_refuses_overwrite(self):
        with tempfile.TemporaryDirectory() as folder, redirect_stdout(io.StringIO()) as out:
            path = Path(folder) / "routes.json"
            args = Namespace(save=path, compare=None, json=True)
            with patch.object(dev, "route_rows", return_value=["a", "a", "b"]):
                dev.routes(args)
                with self.assertRaises(FileExistsError):
                    dev.routes(args)
            out.seek(0)
            out.truncate()
            args.save, args.compare = None, path
            with patch.object(dev, "route_rows", return_value=["a", "b", "c"]):
                dev.routes(args)
            diff = json.loads(out.getvalue())
            self.assertEqual((diff["removed"], diff["added"]), (["a"], ["c"]))


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0]])
