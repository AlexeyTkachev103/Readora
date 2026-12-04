import importlib.util
import plistlib
import tempfile
import unittest
import zipfile
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent

def module(name):
    spec = importlib.util.spec_from_file_location(name, SCRIPTS / f"{name}.py")
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result

class VersionTests(unittest.TestCase):
    def test_first_build_and_later_runs_have_increasing_identifiers(self):
        version = module("build_version")
        self.assertEqual(version.resolve("0.1.0+1", 1, 1), ("0.1.0", "101"))
        self.assertEqual(version.resolve("0.1.0+1", 2, 1), ("0.1.1", "201"))
        self.assertEqual(version.resolve("0.1.0+1", 2, 2), ("0.1.1", "202"))
        self.assertEqual(version.resolve("0.2.0+1", 3, 1), ("0.2.2", "301"))

    def test_invalid_identifiers_are_rejected(self):
        version = module("build_version")
        for args in [("oops",1,1),("0.1.0+1",0,1),("0.1.0+1",1,100)]:
            with self.assertRaises(ValueError):
                version.resolve(*args)

class PackageTests(unittest.TestCase):
    def test_packaging_produces_only_one_versioned_ipa(self):
        package = module("package_ipa")
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            app = root / "Runner.app"
            app.mkdir()
            (app / "Runner").write_bytes(b"native executable fixture")
            (app / "Info.plist").write_bytes(plistlib.dumps({
                "CFBundleExecutable": "Runner",
                "CFBundleIdentifier": "app.vestitsky.readora",
                "CFBundleShortVersionString": "0.1.0",
                "CFBundleVersion": "101",
            }))
            output = root / "action"
            ipa = package.package(app, output, "0.1.0", "101")
            self.assertEqual(ipa.name, "Readora-0.1.0+101-unsigned.ipa")
            self.assertEqual(list(output.iterdir()), [ipa])
            with zipfile.ZipFile(ipa) as archive:
                self.assertIn("Payload/Runner.app/Runner", archive.namelist())
                info = plistlib.loads(archive.read("Payload/Runner.app/Info.plist"))
                self.assertEqual(info["CFBundleShortVersionString"], "0.1.0")
                self.assertEqual(info["CFBundleVersion"], "101")

    def test_wrong_binary_version_is_not_published(self):
        package = module("package_ipa")
        with tempfile.TemporaryDirectory() as folder:
            app = Path(folder) / "Runner.app"
            app.mkdir()
            (app / "Runner").write_bytes(b"fixture")
            (app / "Info.plist").write_bytes(plistlib.dumps({
                "CFBundleExecutable": "Runner",
                "CFBundleShortVersionString": "0.1.0",
                "CFBundleVersion": "1",
            }))
            with self.assertRaises(ValueError):
                package.package(app, Path(folder) / "action", "0.1.1", "201")

if __name__ == "__main__":
    unittest.main()
