# Lesson 01: View Basket

## Goal

Learn how a broken access control flaw lets a user read data from another user.
The lab reproduces the **View Basket** challenge in OWASP Juice Shop.

## Background

Juice Shop gives each user a shopping basket.
The database stores each basket with a numeric ID.
The server must compare the basket owner with the logged-in user.
This lab uses an API that does not make this comparison.
The API accepts any numeric basket ID from a logged-in user.
This flaw is an **Insecure Direct Object Reference (IDOR)**.
IDOR is a type of broken access control flaw.

## Run the Lab

1. Open the **Actions** tab of this repository.
2. Select **juice-shop-lab**.
3. Click **Run workflow**.
4. Select **view_basket**.
5. Click **Run workflow**.
6. Wait for the run to finish.
7. Open the run summary and the artifact.

## Read the Evidence

The runner writes three files to the artifact:

- `homepage.png`: Screenshot of the local lab.
- `report.md`: Summary, steps, evidence, impact, and remediation.
- `evidence.json`: Raw values from the lab.

Compare these values in `evidence.json`:

- `user.basket_id`: Basket ID of the test user.
- `other_basket.requested_id`: Basket ID that the test user requests.
- `own_basket.user_id`: Owner ID of the test user basket.
- `other_basket.user_id`: Owner ID of the returned basket.
- `challenge.solved`: Shows if Juice Shop recorded the solve.

The response can belong to another user when these values are different.

## Think About the Flaw

Ask these questions before you read the remediation:

1. Which value does the client control?
2. Which check does the server omit?
3. What private data can an attacker read?
4. How can the server prove the owner of the basket?

## Remediation

- Read the authenticated user from the server session or token.
- Find the basket of this user on the server.
- Compare the requested basket ID with the basket of this user.
- Return HTTP `403` when the IDs do not match.
- Do not trust the numeric basket ID from the client.
- Add an automated test for access to a basket of another user.

## Report Writing

A good report gives clear evidence and impact.
Use this structure for a real report:

- **Title**: A short description of the flaw.
- **Scope**: The affected URL or endpoint and the allowed target.
- **Steps**: Exact requests and responses that show the flaw.
- **Impact**: The data or action that an attacker can access.
- **Remediation**: A clear fix for the server check.
- **Evidence**: Redacted requests, responses, and timestamps.

Do not include secrets or private data of other people in a report.

## Next Step

After this lesson, try the next lab tasks in this repository.
Use these skills only on systems with written authorization.
