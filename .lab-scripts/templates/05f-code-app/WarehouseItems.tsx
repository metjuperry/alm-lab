import { useState } from "react";
import { useQueryClient } from "@tanstack/react-query";
import { BoxRegular } from "@fluentui/react-icons";
import { PageHeader } from "@/components/PageHeader";
import { RecordGrid, type GridColumn } from "@/components/RecordGrid";
import { RecordFormDialog } from "@/components/RecordFormDialog";
import type { FormField } from "@/components/RecordFormFields";
import { useToast } from "@/hooks/use-toast";
import { useStyles } from "@/styles/WarehouseItems.styles";
import { statusOptions } from "@/utils/OptionSets";

// Types, labels and choices come from the table's schema; widths, the status colours and a date-only
// Created column (the schema carries no date format) are ours
const columns: GridColumn[] = [
  { name: "__PREFIX___name", visualSizeFactor: 220 },
  { name: "__PREFIX___sku", visualSizeFactor: 130 },
  { name: "__PREFIX___availablequantity", visualSizeFactor: 120 },
  { name: "__PREFIX___category", visualSizeFactor: 140 },
  { name: "__PREFIX___locationid", visualSizeFactor: 150 },
  { name: "statecode", visualSizeFactor: 110, metadata: { OptionSet: statusOptions } },
  { name: "createdon", dataType: "DateAndTime.DateOnly", visualSizeFactor: 120 },
];

const sorting = [{ name: "__PREFIX___name", sortDirection: 0 as const }];

// The New Item form: name, SKU, quantity (no negatives) and category are required; the location
// is optional and picked with a lookup over the locations.
const formFields: FormField[] = [
  { name: "__PREFIX___name", required: true },
  { name: "__PREFIX___sku", required: true },
  { name: "__PREFIX___availablequantity", required: true, metadata: { MinValue: 0 } },
  { name: "__PREFIX___category", required: true },
  { name: "__PREFIX___locationid" },
];

export default function WarehouseItemsPage() {
  const styles = useStyles();
  const toast = useToast();
  const queryClient = useQueryClient();
  const [dialogOpen, setDialogOpen] = useState(false);
  const [reloadKey, setReloadKey] = useState(0);

  return (
    <div className={styles.page}>
      <PageHeader
        icon={<BoxRegular />}
        title="Warehouse Items"
        subtitle="Manage your warehouse inventory"
      />

      <RecordGrid
        entityName="__PREFIX___warehouseitem"
        columns={columns}
        sorting={sorting}
        rowClassName="warehouse-item-row"
        commands={[{ id: "new", label: "New Item", icon: "Add", onExecute: () => setDialogOpen(true) }]}
        reloadKey={reloadKey}
      />

      <RecordFormDialog
        open={dialogOpen}
        onOpenChange={setDialogOpen}
        title="Create New Item"
        entityName="__PREFIX___warehouseitem"
        fields={formFields}
        onCreated={() => {
          setReloadKey((key) => key + 1);
          // The quick actions keep their own copies of the items: refetch them on their next visit
          void queryClient.invalidateQueries();
          toast.success("Item created successfully");
        }}
        onCreateFailed={(message) => toast.error("Failed to create item: " + message)}
      />
    </div>
  );
}
