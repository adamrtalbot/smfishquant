---
title: Contributing
markdownPlugin: checklist
---

# `adamrtalbot/smfishquant`: Contributing guidelines

Thanks for taking an interest in improving adamrtalbot/smfishquant. Open an issue on [GitHub](https://github.com/adamrtalbot/smfishquant/issues) for questions, bug reports and ideas.

## Contribution quick start

- [ ] Install Nextflow (26.04 or later), [nf-core tools](https://github.com/nf-core/tools) and [nf-test](https://www.nf-test.com).
- [ ] Check whether an issue about your idea exists. If not, open one.
- [ ] Fork the repository and create a branch.
- [ ] Make your change, following the conventions below.
- [ ] Update `docs/`, `nextflow_schema.json` (`nf-core pipelines schema build`) and `CITATIONS.md` where your change affects them.
- [ ] Run the tests and the linters.
- [ ] Open a pull request against the `dev` branch. Name a branch `patch` only for a critical bug fix, and open that pull request against `main`.

Keep pull requests small and focused. If you use AI tools, review all generated code yourself before you open a pull request.

## Tests and lint

Run the pipeline tests with nf-test:

```bash
nf-test test --profile +docker
```

To run one file, give its path, for example `nf-test test tests/nuclei.nf.test --profile +docker`. To run the tests of one module, give the module path, for example `nf-test test modules/local/galaxy/autothreshold`. Update snapshots with `--update-snapshots` only when you expect the output to change.

Lint the code and the pipeline:

```bash
nextflow lint .
nf-core pipelines lint
prek run --all-files
```

GitHub Actions runs the same checks on every pull request.

## Module conventions

- **Tools come from nf-core modules where one exists.** Install it with `nf-core modules install`. Do not edit an installed module by hand: record a change with `nf-core modules patch`.
- **Local modules** live in `modules/local/` and follow the nf-core module layout: `main.nf`, `meta.yml`, `environment.yml` and `tests/`.
- **Python code goes in the module's `templates/` directory** and runs with the `template` directive. Do not put it in `bin/`, because `bin/` is not on the `PATH` of a pipeline that includes this one.
- **Samples travel as `[meta, file]` tuples**, as in nf-core. Each module takes `meta` first and names its outputs.
- **Every module test snapshots `versions.yml`** and runs without network access. A module that needs a container runs with Docker enabled in its own `tests/nextflow.config`.
- **Resources** use the standard `process_*` labels, with values set in `conf/base.config`. Tool arguments come from `task.ext.args` in `conf/modules.config`.
- **Parameters** have a default in `nextflow.config` and an entry with help text in `nextflow_schema.json`.

## The metro map

The metro map is drawn from `docs/images/smfishquant_metro_map.mmd`. After you change the workflow, edit the `.mmd` file and render it again:

```bash
pip install nf-metro==3.3.0
nf-metro render docs/images/smfishquant_metro_map.mmd -o docs/images/smfishquant_metro_map.svg
```
