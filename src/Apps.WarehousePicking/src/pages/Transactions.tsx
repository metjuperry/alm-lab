import { useState } from "react";
import { useQueryClient } from "@tanstack/react-query";
import { ArrowSwapRegular } from "@fluentui/react-icons";
import { PageHeader } from "@/components/PageHeader";
import { RecordGrid, type GridColumn } from "@/components/RecordGrid";
import { RecordFormDialog } from "@/components/RecordFormDialog";
import type { FormField } from "@/components/RecordFormFields";
import { useToast } from "@/hooks/use-toast";
import { useStyles } from "@/styles/Transactions.styles";

const columns: GridColumn[] = [
  { name: "lab_name", visualSizeFactor: 240 },
  { name: "lab_quantity", visualSizeFactor: 110 },
  { name: "lab_transactiontype", visualSizeFactor: 130 },
  { name: "lab_itemid", visualSizeFactor: 200 },
  { name: "lab_transactiondate", visualSizeFactor: 160 },
];

const sorting = [{ name: "lab_transactiondate", sortDirection: 1 as const }];

// The New Transaction form: every field is required, and a quantity must be at least 1 - the
// direction comes from the type. The item is picked with a lookup over the items.
const formFields: FormField[] = [
  { name: "lab_name", required: true },
  { name: "lab_itemid", required: true },
  { name: "lab_quantity", required: true, metadata: { MinValue: 1 } },
  { name: "lab_transactiontype", required: true },
];

// Booked now: the form doesn't ask for the date
const createValues = () => ({ lab_transactiondate: new Date().toISOString() });

export default function TransactionsPage() {
  const styles = useStyles();
  const toast = useToast();
  const queryClient = useQueryClient();
  const [dialogOpen, setDialogOpen] = useState(false);
  const [reloadKey, setReloadKey] = useState(0);

  return (
    <div className={styles.page}>
      <PageHeader
        icon={<ArrowSwapRegular />}
        title="Transactions"
        subtitle="All warehouse transactions"
      />

      <RecordGrid
        entityName="lab_warehousetransaction"
        columns={columns}
        sorting={sorting}
        commands={[{ id: "new", label: "New Transaction", icon: "Add", onExecute: () => setDialogOpen(true) }]}
        reloadKey={reloadKey}
      />

      <RecordFormDialog
        open={dialogOpen}
        onOpenChange={setDialogOpen}
        title="Create New Transaction"
        entityName="lab_warehousetransaction"
        fields={formFields}
        createValues={createValues}
        onCreated={() => {
          setReloadKey((key) => key + 1);
          // A transaction changes its item's quantity: the quick actions' copies are stale
          void queryClient.invalidateQueries();
          toast.success("Transaction created successfully");
        }}
        onCreateFailed={(message) => toast.error("Failed to create transaction: " + message)}
      />
    </div>
  );
}
