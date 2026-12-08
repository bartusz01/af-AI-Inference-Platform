
#!/usr/bin/env python3

from pathlib import Path
import sys
import yaml

APPLICATIONS_DIR = Path("infra/gitops/clusters")
REQUIRED_PROJECT = "platform"


def main():
    errors = []
    checked = 0

    for path in sorted(APPLICATIONS_DIR.rglob("*.yaml")):
        try:
            with path.open(encoding="utf-8") as file:
                documents = yaml.safe_load_all(file)

                for document in documents:
                    if not isinstance(document, dict):
                        continue

                    if document.get("kind") != "Application":
                        continue

                    checked += 1
                    name = document.get("metadata", {}).get(
                        "name", "<unnamed>"
                    )
                    project = document.get("spec", {}).get("project")

                    if project != REQUIRED_PROJECT:
                        errors.append(
                            f"{path}: Application '{name}' "
                            f"must use spec.project: "
                            f"{REQUIRED_PROJECT}, got: {project!r}"
                        )

        except yaml.YAMLError as error:
            errors.append(f"{path}: Invalid YAML: {error}")

    if errors:
        print("Argo CD Application project validation failed:")
        for error in errors:
            print(f"  - {error}")
        sys.exit(1)

    print(
        f"Validated {checked} child Application(s). "
        f"All use project '{REQUIRED_PROJECT}'."
    )


if __name__ == "__main__":
    main()
