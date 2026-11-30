import { useCallback, useEffect, useRef, useState } from "react";
import { Grid, NestedControlRenderer, useCodeAppDataset, useEventEmitter, usePcfContext } from "@talxis/base-controls";
import type { ICommand, IColumn } from "@talxis/client-libraries";
import { RecordCards } from "@/components/RecordCards";
import { useIsPhone } from "@/hooks/UseIsPhone";
import { useToast } from "@/hooks/use-toast";
import { hasRecordPage } from "@/utils/Entities";

/** A column by name; the table's schema supplies its type, label and choices. Anything set here wins. */
export type GridColumn = Partial<IColumn> & { name: string };

type RecordGridProps = {
  /** A table registered in utils/Entities.ts. */
  entityName: string;
  /** Keep this array stable (define it at module level): the dataset is built from it once. */
  columns: GridColumn[];
  /** Only the records matching it (e.g. one item's transactions); set once, when the grid mounts. */
  filter?: ComponentFramework.PropertyHelper.DataSetApi.FilterExpression;
  /** The starting sort order; the user can re-sort from the column headers. */
  sorting?: ComponentFramework.PropertyHelper.DataSetApi.SortStatus[];
  /** Class put on every AG Grid row, e.g. as a stable hook for UI tests. */
  rowClassName?: string;
  /** Buttons for the grid's ribbon, ahead of the dataset's own (Refresh, ...). The ribbon is shown
   *  when there are any. */
  commands?: GridCommand[];
  /** Changing it reloads the records, e.g. after the page created one. */
  reloadKey?: unknown;
};

type GridCommand = {
  id: string;
  label: string;
  /** A Fluent (v8) icon name, e.g. "Add". */
  icon: string;
  onExecute: () => unknown;
};

// A dataset command as the ribbon wants it
function toCommand({ id, label, icon, onExecute }: GridCommand): ICommand {
  return {
    commandId: id,
    commandButtonId: id,
    label,
    tooltip: label,
    icon,
    canExecute: true,
    shouldBeVisible: true,
    children: [],
    controlType: "",
    execute: async () => {
      await onExecute();
    },
  };
}

// A TALXIS base-controls Grid over one of the app's tables: the dataset comes from CodeAppProvider
// (useCodeAppDataset), so the records are read through the table's generated service, and sorting,
// filtering and paging run on the server. Record names link to the table's page when it has one,
// opened like any control would: context.navigation.openForm. With `commands` it carries the dataset
// ribbon on top, like a model-driven grid: our commands plus the dataset's own (Refresh re-queries).
export function RecordGrid({ entityName, columns, filter, sorting, rowClassName, commands, reloadKey }: RecordGridProps) {
  const context = usePcfContext();
  const toast = useToast();
  const isPhone = useIsPhone();
  const canOpen = hasRecordPage(entityName);
  const dataset = useCodeAppDataset(entityName, { columns });

  // The interceptor below is set once; it must still see the latest commands
  const commandsRef = useRef(commands);
  commandsRef.current = commands;
  const showRibbon = !!commands;

  useState(() => {
    const provider = dataset.getDataProvider();
    if (filter) provider.setFiltering(filter);
    if (sorting) provider.setSorting(sorting);
    dataset.setInterceptor("onRetrieveRecordCommand", async (options, defaultAction) => {
      const defaults = await defaultAction(options);
      return [...(commandsRef.current ?? []).map(toCommand), ...defaults];
    });
  });

  // A failed load shows in the grid; say it as a toast too, as the rest of the app does
  useEventEmitter(dataset, "onError", (errorMessage: string) => {
    toast.error("Failed to load the records: " + errorMessage);
  });

  // The cards (phones) don't load the dataset themselves, and the page may ask for a reload
  useEffect(() => {
    void dataset.refresh();
  }, [dataset, reloadKey]);

  // The ribbon's commands, asked from the dataset again whenever it has new data (their state, e.g.
  // Save, follows it); null until the first answer
  const [ribbonCommands, setRibbonCommands] = useState<ICommand[] | null>(null);
  const loadRibbonCommands = useCallback(() => {
    void dataset.retrieveRecordCommand([], [], false, false, false).then(setRibbonCommands);
  }, [dataset]);
  useEffect(() => {
    if (showRibbon) loadRibbonCommands();
  }, [showRibbon, loadRibbonCommands]);
  useEventEmitter(dataset, "onNewDataLoaded", () => showRibbon && loadRibbonCommands());

  // A phone has no room for a table: the same records as cards (see RecordCards)
  const grid = isPhone ? (
    <RecordCards
      dataset={dataset}
      onOpen={
        canOpen
          ? (id) => {
              void context.navigation
                .openForm({ entityName, entityId: id })
                .then(undefined, (err) => toast.error("Failed to open the record: " + String(err)));
            }
          : undefined
      }
    />
  ) : (
    <Grid
      context={context}
      parameters={{
        Grid: dataset,
        SelectableRows: { raw: "none" },
        EnableNavigation: { raw: canOpen },
        EnableOptionSetColors: { raw: true },
      }}
      onOverrideComponentProps={(props) => ({ ...props, rowClass: rowClassName })}
    />
  );
  if (!showRibbon) return grid;

  return (
    <div>
      <NestedControlRenderer
        context={context}
        parameters={{
          ControlName: "Ribbon",
          Bindings: {
            Commands: { type: "Object", value: ribbonCommands ?? [], isStatic: true },
            Loading: { type: "TwoOptions", value: ribbonCommands === null, isStatic: true },
          },
        }}
      />
      {grid}
    </div>
  );
}
