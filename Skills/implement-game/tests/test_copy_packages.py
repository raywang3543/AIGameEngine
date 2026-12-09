import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).resolve().parents[1] / "scripts/copy_packages.py"


class CopyPackagesTest(unittest.TestCase):
    def test_copies_from_plans_without_reading_other_plan_files(self):
        with tempfile.TemporaryDirectory() as directory:
            workspace = Path(directory)
            plan = workspace / "project/plans"
            plan.mkdir(parents=True)
            plugin_plan = plan / "plugin-plan.md"
            plugin_plan.write_text(
                "# 插件计划\n\n"
                "包名 | 用途 | 依赖\n"
                "--- | --- | ---\n"
                "| [`game_net`](../../Templates/project/packages/GameNet/pubspec.yaml)"
                "（目录 `GameNet`） | 房间 | 无 |\n"
                "| `game_net_flutter` (目录: `GameNet/flutter_adapter`) | Web | `game_net` |\n"
                "| `game_asset`（目录 `GameAsset`） | 资源 | 无 |\n",
                encoding="utf-8",
            )
            (plan / "game-design.md").write_text("[待补参考](references/missing.md)\n", encoding="utf-8")
            templates = workspace / "Templates/project/packages"
            packages = workspace / "project/packages"
            manifests = {
                "GameNet": "name: game_net\n",
                "GameNet/flutter_adapter": "name: game_net_flutter\n",
                "GameAsset": "name: game_asset\n",
            }
            for package, content in manifests.items():
                source = templates / package
                source.mkdir(parents=True)
                (source / "pubspec.yaml").write_text(content, encoding="utf-8")
            installed = packages / "GameAsset"
            installed.mkdir(parents=True)
            local_manifest = "name: game_asset\nversion: 2.0.0\n"
            (installed / "pubspec.yaml").write_text(local_manifest, encoding="utf-8")
            local_asset = installed / "local.txt"
            local_asset.write_text("local asset", encoding="utf-8")
            unlisted = packages / "Unlisted"
            unlisted.mkdir()
            unlisted_manifest = unlisted / "pubspec.yaml"
            unlisted_manifest.write_text("name: unlisted\n", encoding="utf-8")

            command = [sys.executable, str(SCRIPT), "--workspace", str(workspace)]
            preview = subprocess.run([*command, "--dry-run"], capture_output=True, text=True)
            self.assertEqual(preview.returncode, 0, preview.stderr)
            self.assertIn("跳过已有插件 project/packages/GameAsset", preview.stdout)
            self.assertIn("计划复制 GameNet", preview.stdout)
            self.assertFalse((packages / "GameNet").exists())

            for _ in range(2):
                result = subprocess.run(command, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(local_asset.read_text(encoding="utf-8"), "local asset")
                self.assertEqual(unlisted_manifest.read_text(encoding="utf-8"), "name: unlisted\n")
                for package, content in {**manifests, "GameAsset": local_manifest}.items():
                    installed_manifest = packages / package / "pubspec.yaml"
                    self.assertEqual(installed_manifest.read_text(encoding="utf-8"), content)

    def test_copies_missing_nested_package_under_existing_parent(self):
        with tempfile.TemporaryDirectory() as directory:
            workspace = Path(directory)
            plan = workspace / "project/plans"
            plan.mkdir(parents=True)
            (plan / "plugin-plan.md").write_text(
                "| 包名 | 用途 | 依赖 |\n"
                "| --- | --- | --- |\n"
                "| `game_net`（目录 `GameNet`） | 房间 | 无 |\n"
                "| `game_net_flutter`（目录 `GameNet/flutter_adapter`） | Web | `game_net` |\n",
                encoding="utf-8",
            )
            adapter = "flutter_adapter"
            source = workspace / "Templates/project/packages/GameNet" / adapter
            source.mkdir(parents=True)
            adapter_manifest = "name: game_net_flutter\n"
            (source / "pubspec.yaml").write_text(adapter_manifest, encoding="utf-8")
            installed = workspace / "project/packages/GameNet"
            installed.mkdir(parents=True)
            parent_manifest = "name: game_net\nversion: 2.0.0\n"
            (installed / "pubspec.yaml").write_text(parent_manifest, encoding="utf-8")

            command = [sys.executable, str(SCRIPT), "--workspace", str(workspace)]
            result = subprocess.run(command, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((installed / "pubspec.yaml").read_text(encoding="utf-8"), parent_manifest)
            self.assertEqual((installed / adapter / "pubspec.yaml").read_text(encoding="utf-8"), adapter_manifest)


if __name__ == "__main__":
    unittest.main()
