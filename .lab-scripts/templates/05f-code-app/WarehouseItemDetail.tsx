import { useState } from "react";
import { useParams, useNavigate } from "react-router-dom";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { __PASCAL___warehouseitemsService } from "@/generated/services/__PASCAL___warehouseitemsService";
import { statusOptions } from "@/utils/OptionSets";
import {
  Body1,
  Button,
  Skeleton,
  SkeletonItem,
} from "@fluentui/react-components";
import { ArrowLeftRegular } from "@fluentui/react-icons";
import { RecordDetailForm } from "@/components/RecordDetailForm";
import { RecordFormDialog } from "@/components/RecordFormDialog";
import type { FormField } from "@/components/RecordFormFields";
import { RecordGrid, type GridColumn } from "@/components/RecordGrid";
import { useToast } from "@/hooks/use-toast";
import { useStyles } from "@/styles/WarehouseItemDetail.styles";
import { serviceResult } from "@/utils/ServicePayload";

const transactionColumns: GridColumn[] = [
  { name: "__PREFIX___name", visualSizeFactor: 240 },
  { name: "__PREFIX___quantity", visualSizeFactor: 110 },
  { name: "__PREFIX___transactiontype", visualSizeFactor: 130 },
  { name: "__PREFIX___transactiondate", visualSizeFactor: 160 },
];

const transactionSorting = [{ name: "__PREFIX___transactiondate", sortDirection: 1 as const }];

// The New Transaction form for this item (the item itself is bound on create): name, quantity of at
// least 1 - the direction comes from the type - and type are all required.
const formFields: FormField[] = [
  { name: "__PREFIX___name", label: "Transaction Name", required: true },
  { name: "__PREFIX___quantity", required: true, metadata: { MinValue: 1 } },
  { name: "__PREFIX___transactiontype", required: true },
];

// The item's detail form: name, SKU and category are required; the quantity is shown but not
// editable (only transactions change it, so the ledger and the quantity can't drift), and so is the
// status. The location is a lookup over the locations.
const itemFields: FormField[] = [
  { name: "__PREFIX___name", required: true },
  { name: "__PREFIX___sku", required: true },
  { name: "__PREFIX___availablequantity", disabled: true, testId: "item-detail-qty" },
  { name: "__PREFIX___category", required: true },
  { name: "__PREFIX___locationid" },
  { name: "statecode", disabled: true, metadata: { OptionSet: statusOptions } },
];

export default function WarehouseItemDetailPage() {
  const styles = useStyles();
  const toast = useToast();
  const navigate = useNavigate();
  const { id } = useParams<{ id: string }>();
  const queryClient = useQueryClient();
  const [dialogOpen, setDialogOpen] = useState(false);
  // Bumped when something else changed the item (e.g. a transaction): the form reloads
  const [itemVersion, setItemVersion] = useState(0);
  const [transactionsVersion, setTransactionsVersion] = useState(0);

  // The item's name for the header; the form loads the item itself
  const { data: item, isLoading: itemLoading } = useQuery({
    queryKey: ["warehouseItem", id],
    queryFn: async () => {
      const result = await serviceResult(__PASCAL___warehouseitemsService.get(id!, { select: ["__PREFIX___warehouseitemid", "__PREFIX___name"] }));
      return result.data;
    },
    enabled: !!id,
  });

  if (itemLoading) {
    return (
      <Skeleton className={styles.page}>
        <SkeletonItem className={styles.skeletonTitle} />
        <SkeletonItem className={styles.skeletonCards} />
        <SkeletonItem className={styles.skeletonTable} />
      </Skeleton>
    );
  }

  if (!item) {
    return (
      <div className={styles.page}>
        <Body1 className={styles.muted}>Item not found.</Body1>
        <div>
          <Button appearance="transparent" icon={<ArrowLeftRegular />} onClick={() => navigate("/items")}>
            Back to items
          </Button>
        </div>
      </div>
    );
  }

  return (
    <div className={styles.page}>
      <div className={styles.details}>
        <RecordDetailForm
          entityName="__PREFIX___warehouseitem"
          recordId={id!}
          reloadKey={itemVersion}
          fields={itemFields}
          columnCount={3}
          title={item.__PREFIX___name ?? ""}
          onBack={() => navigate("/items")}
          onSaved={() => {
            // Every list shows the same few records (Pick, Receive and the other tabs keep their own copies
            // for five minutes), so a change makes all of them stale: refetch what is on screen, the rest on its next visit
            void queryClient.invalidateQueries();
            toast.success("Item saved");
          }}
          onSaveFailed={(message) => toast.error("Failed to save item: " + message)}
          tabs={[
            {
              id: "transactions",
              label: "Transactions",
              // The grid's own ribbon carries New Transaction (and Refresh), like a model-driven subgrid
              content: (
                <RecordGrid
                  key={id}
                  entityName="__PREFIX___warehousetransaction"
                  columns={transactionColumns}
                  sorting={transactionSorting}
                  filter={{ filterOperator: 0, conditions: [{ attributeName: "__PREFIX___itemid", conditionOperator: 0, value: id! }] }}
                  commands={[
                    { id: "new", label: "New Transaction", icon: "Add", onExecute: () => setDialogOpen(true) },
                  ]}
                  reloadKey={transactionsVersion}
                />
              ),
            },
          ]}
        />
      </div>

      <RecordFormDialog
        open={dialogOpen}
        onOpenChange={setDialogOpen}
        title={`New Transaction for ${item.__PREFIX___name}`}
        entityName="__PREFIX___warehousetransaction"
        fields={formFields}
        createValues={() => ({ __PREFIX___itemid: id, __PREFIX___transactiondate: new Date().toISOString() })}
        onCreated={() => {
          // The server changed the item's quantity
          setTransactionsVersion((version) => version + 1);
          setItemVersion((version) => version + 1);
          void queryClient.invalidateQueries();
          toast.success("Transaction created");
        }}
        onCreateFailed={(message) => toast.error("Failed to create transaction: " + message)}
        submitTestId="submit-transaction"
      />
    </div>
  );
}
