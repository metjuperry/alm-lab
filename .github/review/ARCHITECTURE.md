# How this app is built

This is the cookbook the review agent reads before it looks at a pull request. It describes
where each kind of thing lives in this repository and how a change is expected to look.
It says what to do, not what to avoid: a reviewer compares the change against it.

## Where a business rule lives

- Business rules about data live on the server, in Dataverse plugins in `src/Plugins.Warehouse/`.
  A rule there holds for every client: the picking code app, the model-driven app, an agent,
  a script or a direct API call.
- The stock rule has one home: `ValidateWarehouseTransactionPlugin` (PreValidation, Create of
  `lab_warehousetransaction`) refuses an outbound transaction when the requested quantity is
  greater than `lab_availablequantity`.
- Stock movements have one home: `SubtractQuantityPlugin` (PostOperation) adds inbound and
  subtracts outbound quantities, inside the same database transaction as the record.
- A new rule that decides whether data is valid goes into a plugin, with its step declared by
  the `[PluginStep]` attribute, and gets a unit test in `src/Tests.Plugins/`.
- Front ends show the result of a rule and display the server's error message. The picking app
  (`src/Apps.WarehousePicking/`) and the form scripts (`src/Scripts.UI/`) may read quantities to
  display them, and they post transactions and let the server decide.

## Where security lives

- Access is granted by the two roles in `src/Solutions.Security/Roles/`: Warehouse worker and
  Warehouse manager. A change that needs a new privilege adds exactly that privilege to the role
  that needs it, and the pull request says why.
- Filtering by business unit, owner or role happens on the server through roles and Dataverse
  security. A front end receives only the records the user is allowed to read.
- Credentials come from the pipeline's workload identity federation and connection references.
  Code and config files contain no secrets, keys or tenant-specific IDs.

## How components are created

- Dataverse components (tables, columns, forms, views, roles, plugins steps) are scaffolded with
  `txc workspace component create` from the templates, not written by hand.
- Each component is defined once. Before adding a component, theme, helper or constant, the
  author looks for an existing one and reuses it.

## How tests are kept

- Plugin tests (`src/Tests.Plugins/`, MSTest with FakeXrmEasy) assert exact values: the exact
  remaining quantity, the exact error message with the numbers in it.
- When behaviour changes on purpose, the pull request adds or updates a test that describes the
  new behaviour, and the old assertions stay as exact as they were.
- Script tests live in `src/Tests.Scripts/` (Jest), UI tests in `src/Tests.UI/` (Reqnroll and
  Playwright).
