# Foundry Transforms (hatch)

A Python repository for building and publishing **Foundry transforms** using the
`hatch-foundry` plugin.

## Set up your environment

We recommend developing in a VS Code workspace or with the Palantir extension for VS Code. Both set up the environment for you automatically, so you can skip the setup commands below, and they provide useful features for building Python transforms in Foundry.

Otherwise, to use Hatch from your own terminal, run this once per shell session to fetch the
`hatch-foundry` plugin and activate a local virtual environment:

On macOS or Linux:

```bash
source ./local-dev-setup.sh
```

On Windows, run the setup script in PowerShell:

```powershell
. .\local-dev-setup.ps1
```

## Commands

Run these commands from the repository root:

| Command | What it does |
|---|---|
| `hatch run preview <file> [<transform>]` | Preview a transform against live Foundry data. See [Preview a transform](#preview-a-transform) |
| `hatch test` | Run the tests in `tests/`. Use `hatch -v test` to see test output as it runs |
| `hatch check fmt` | Verify the formatting in the project (run with `--fix` before committing to reformat the code) |
| `hatch check code` | Run static analysis on the project (run with `--fix` before committing to apply the safe fixes) |
| `hatch check types` | Check the project for type errors |
| `hatch run validate` | Run the `validate` script defined in your `pyproject.toml` file, such as tests and static analysis. CI runs this script on every commit before building and publishing your transforms |

## Write transforms

Your transforms code goes under `src/python_transforms/datasets/`:

- Edit `src/python_transforms/datasets/examples.py` or create a new Python file to define new transforms.
- New files added under `src/python_transforms/datasets/` are discovered automatically by the pipeline in `src/python_transforms/pipeline.py`.

The pipeline is registered through the `transforms.pipelines` entry point in `pyproject.toml` (`python_transforms.pipeline:my_pipeline`). Update it if you rename the package.

## Add dependencies

Add pip packages to `[project] dependencies` in `pyproject.toml`, or use the **Libraries** side panel.

Add test-only packages to `extra-dependencies` under `[tool.hatch.envs.hatch-test]`, and packages only available from conda to `conda-dependencies` under `[tool.hatch.envs.default]`.

## Preview a transform

Preview runs a transform against live Foundry data and shows the result, without publishing your changes. In VS Code, select **Preview** above the transform function, or run it from a terminal.

Pass the file and the name of the transform function. For example, to preview `compute` in the template's example file:

```bash
hatch run preview src/python_transforms/datasets/examples.py compute
```

- Omit the transform name to list the transforms in the file.
- Append `--json` to output the result as JSON.

## Test and validate

Put tests in `tests/`. The test environment includes `pytest-transforms`.

CI runs only the commands in the `validate` script in `pyproject.toml`. The template has `hatch test` and the `hatch check` commands commented out, so CI runs no tests or checks until you uncomment them. You can also add your own commands to the script. It runs before your transforms are built and published.

### Configuring type checking

`hatch check types` and VS Code use different type checkers, and you can configure both in `pyproject.toml`:

- `hatch check types` runs **Pyrefly**. By default it uses the relaxed `legacy` preset, which only checks functions that have type annotations. To change it, add a `[tool.pyrefly]` section, for example:

  ```toml
  [tool.pyrefly]
  project-includes = ["src", "tests"]
  search-path = ["src"]
  preset = "default"
  ```

  Once this section exists, Hatch no longer generates the Pyrefly config for you, so keep `project-includes` and `search-path`.

- VS Code runs **basedpyright**, which by default only shows a few type errors. To change it, add a `[tool.basedpyright]` section with a `typeCheckingMode`, for example `"standard"` or `"strict"`.

  To make VS Code show roughly the same errors as `hatch check types` with Pyrefly's default `legacy` preset, add:

  ```toml
  [tool.basedpyright]
  typeCheckingMode = "basic"
  analyzeUnannotatedFunctions = false
  ```

## After you commit

CI validates, builds and publishes your transforms. Publishing does not build your datasets: once **Publish transforms** succeeds, build the output dataset to run your code.

CI then commits any updated lockfiles and `transforms-shrinkwrap.yml` in an `Update lockfiles and transforms shrinkwrap [skip ci]` commit. Pull it before you continue working locally.
