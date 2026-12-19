"""Build the sidebar index from the exact bytes GitHub serves as Git blobs."""
import json
import subprocess
from pathlib import Path

root = Path("tabs")
folders = []
for folder in sorted(root.iterdir()):
    if folder.name == "manifest.json":
        continue
    meta = json.loads((folder / "folder.json").read_bytes())
    refs = []
    for path in sorted(folder.glob("*.json")):
        if path.name == "folder.json":
            continue
        tab = json.loads(path.read_bytes())
        sha = subprocess.check_output(
            ["git", "hash-object", "--no-filters", str(path)], text=True
        ).strip()
        refs.append(dict(id=tab["id"], path=path.as_posix(), sha=sha))
    folders.append(dict(label=meta["label"], icon=meta["icon"], tabs=refs))

manifest = json.dumps(dict(schema=1, folders=folders), indent=2, ensure_ascii=False)
(root / "manifest.json").write_bytes((manifest + "\n").encode())
