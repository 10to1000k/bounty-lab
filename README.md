# Bounty Lab

This repository holds security training labs.
All lab tasks run on GitHub-hosted Ubuntu runners.
No lab tool runs on a local computer.
The workflows use only `localhost` inside each runner.

## Safety Rules

- Test only systems that are in your authorized scope.
- Use this repository for training labs only.
- Do not send scan traffic to the public Internet.
- Do not add secrets or personal tokens to the workflow files.
- Keep workflow permissions to `contents: read`.

## First Lab: OWASP Juice Shop

The first lab uses OWASP Juice Shop version `v20.5.0`.
The workflow starts a temporary Docker container on port `3000`.
The runner is temporary.
Each workflow run gets a clean database.

## Run a Lab Task

1. Open the **Actions** tab.
2. Select **juice-shop-lab**.
3. Click **Run workflow**.
4. Select a task.
5. Click **Run workflow**.
6. Wait for the run to finish.
7. Open the run summary or the artifact.

The artifact name is `juice-shop-lab-<run>-<task>`.
The artifact expires after 1 day.

## Tasks

- `baseline`: Start the lab and capture the home page.
- `view_basket`: Show a broken access control flaw in the basket API.

## Repository Layout

- `.github/workflows/lab-juice-shop.yml`: Lab workflow.
- `scripts/run_lab.py`: Lab tasks and report builder.
- `scripts/lab_lib.py`: Shared helpers for requests, browser capture, and outputs.
- `docs/lessons/01-view-basket.md`: Lesson notes for the first flaw.
- `artifacts/`: Temporary output on the runner. Git ignores this folder.

## Report Output

The runner writes these files to `artifacts/`:

- `homepage.png`: Screenshot of the Juice Shop home page.
- `report.md`: Short lab report.
- `evidence.json`: Machine-readable evidence.

GitHub stores these files as a workflow artifact.
The runner discards its temporary files after the job.
