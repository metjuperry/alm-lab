# How we build Power Platform apps

This is the cookbook the review agent reads before it looks at a pull request. It describes how
we engineer a TALXIS / Power Platform / Dataverse app in any repository, not one app in
particular. It says what to do, not what to avoid: a reviewer compares the change against it.

It follows the `implement` skills in [TALXIS/skills](https://github.com/TALXIS/skills), the
cookbook the writing agent uses, and the `txc` docs. The agent that writes the change and the
agent that reviews it read the same rules.

## The repository's own convention comes first

1. The repository's existing convention: folders, project names, how components are split across
   Dataverse solutions. New work goes into the existing structure.
2. Otherwise an explicit decision recorded in the repository (README, docs, this folder).
3. Otherwise the defaults below.

Find what each project is for by reading it, not by its name: `dotnet sln list`, then the
`<ProjectType>` in each project file. A change is judged against the repository's real layout.

## One home for every kind of thing

By default everything lives under `src/`, and each concern has its own Dataverse solution, so
schema, logic, UI and access changes stay out of each other's diffs and can be owned and
deployed on their own:

| What | Lives in (default) |
|---|---|
| Tables, columns, relationships, option sets | the data-model solution (`Solutions.DataModel`) |
| Plugin registrations, Dataverse workflows, business rules | the logic solution (`Solutions.Logic`) |
| Forms, views, model-driven apps, sitemaps | the UI solution (`Solutions.UI`) |
| Security roles, field-level security | the security solution (`Solutions.Security`) |
| Custom connectors | the connector solution (`Solutions.Connectors`) |
| Plugin code, scripts, code apps, generative pages | their own projects (`Plugins.*`, `Scripts.*`, `Apps.*`, `GenPages.*`), referenced by the solution that ships them |
| The deployable package | the package project (`Packages.*`); its references set the import order |

- Each component is defined once. A table is defined in one solution; another solution uses it
  through a `Behavior=Existing` reference, never a copy. The same holds for helpers, constants,
  themes and UI components in code: before adding one, the author finds the existing one and
  reuses it.
- Components are scaffolded with `txc workspace component create` from the `pp-*` templates.
  Solution XML is generated, not written by hand.
- Local first: every change is built and checked in the repository (`dotnet build` at the root).
  An environment is touched only to deploy; changes made by hand in Dev are pulled back to source.

## Business rules live on the server

- A rule that decides whether data is valid runs on the server, in a plugin, so it holds for every
  client: a model-driven app, a code app, an agent, a script, a direct API call.
- Reject invalid input in a **Pre-validation** step, before the database transaction, with an
  `InvalidPluginExecutionException` and a message a user can read.
- Make related writes in a **Post-operation** step, inside the transaction, so they commit or
  roll back with the record that triggered them.
- When a class runs is declared with `[PluginStep]` on the class; the build generates the step.
  The code lives in the plugin project, its registration in the logic solution.
- Front ends display the result of a rule. A code app checks `success` on every data call and
  shows `error.message`, so a save the server refused is shown as refused. A front end may repeat
  a check to give faster feedback only when the server still enforces it, and then it says so in a
  comment that names the server rule.

## Access is designed, not accumulated

- Roles model personas (a picker, a manager), not people.
- Each role gets the privileges its workflow needs, at the shallowest depth that works:
  Basic (own records), then Local (business unit), Deep, Global.
- A change that needs a new privilege adds exactly that privilege to the role that needs it, and
  the pull request says why.
- Data is filtered by the server through roles. A front end receives only what the user may read.
- Test users and automation get least-privileged roles. Pipelines sign in with workload identity
  federation and an application user with only the roles it needs. Code and config contain no
  secrets.

## Tests describe behaviour exactly

- Server logic has unit tests (FakeXrmEasy), client scripts have unit tests (Jest), screens have
  BDD UI tests (Reqnroll and Playwright).
- Assertions are exact: the exact resulting value, the exact error with the numbers in it.
- A change of behaviour comes with a test that describes the new behaviour. Existing tests keep
  their precision; when one changes, the pull request says which behaviour changed and why.
- BDD scenarios have 3 to 5 steps: Given sets context, When is one action, Then is an observable
  outcome. Selectors and waits live in step definitions, with test-id selectors and no fixed sleeps.

## Shipping

- Dev gets unmanaged solutions, every environment after it gets managed ones. Production holds
  managed solutions only.
- Only the pipeline deploys beyond Dev, from a built package, after the pull request has passed
  its checks and been merged.
