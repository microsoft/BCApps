"""Generates the scenario PDFs into ../../.resources/Pdfs (every variant with its own document, of every scenario).

    python generate.py              # all scenarios
    python generate.py simple       # scenarios whose AL name contains 'simple'
    python generate.py --list       # scenario / variant / layout / file, nothing written
    python generate.py --check      # exit 1 if a committed PDF is missing, outdated or no longer generated

Standard library only (no pip install). The PDFs are committed (they are the app's resources, and the build doesn't
run Python): regenerate them after changing a document, --check tells whether that was forgotten. Output is
reproducible: unchanged facts give identical files.
"""
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from scenarios import SCENARIOS  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / ".resources" / "Pdfs"


def check(selected) -> int:
    problems = []
    with tempfile.TemporaryDirectory() as tmp:
        fresh = {path.name: path.read_bytes() for scenario in selected for path in scenario.render(Path(tmp))}
    for name, content in sorted(fresh.items()):
        committed = OUT / name
        if not committed.exists():
            problems.append(f"missing   {name}")
        elif committed.read_bytes() != content:
            problems.append(f"outdated  {name}")
    if len(selected) == len(SCENARIOS):
        problems += [f"stale     {p.name} (no scenario generates it)" for p in sorted(OUT.glob("*.pdf")) if p.name not in fresh]
    for problem in problems:
        print(problem)
    if problems:
        print("Run generate.py and commit the PDFs.")
        return 1
    print(f"{len(fresh)} PDFs up to date.")
    return 0


def main(argv: list[str]) -> int:
    patterns = [a.lower() for a in argv if not a.startswith("--")]
    selected = [s for s in SCENARIOS if not patterns or any(p in s.al_name.lower() for p in patterns)]
    if "--check" in argv:
        return check(selected)
    if "--list" in argv:
        for scenario in selected:
            scenario.check()
            for variant in scenario.variants:
                layout, _ = scenario.document(variant)
                print(f"{scenario.al_name:<26} {variant.code:<20} {layout.name:<12} {scenario.pdf_file(variant)}")
        return 0
    OUT.mkdir(parents=True, exist_ok=True)
    for scenario in selected:
        for path in scenario.render(OUT):
            print("wrote", path.name)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
