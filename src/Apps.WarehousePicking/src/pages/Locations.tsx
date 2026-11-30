import { useState } from "react";
import { LocationRegular } from "@fluentui/react-icons";
import { PageHeader } from "@/components/PageHeader";
import { RecordFormDialog } from "@/components/RecordFormDialog";
import type { FormField } from "@/components/RecordFormFields";
import { RecordGrid, type GridColumn } from "@/components/RecordGrid";
import { useToast } from "@/hooks/use-toast";
import { useStyles } from "@/styles/Locations.styles";

const columns: GridColumn[] = [
  { name: "lab_name", visualSizeFactor: 200 },
  { name: "lab_address", visualSizeFactor: 260 },
  { name: "lab_capacity", visualSizeFactor: 110 },
  { name: "lab_isactive", visualSizeFactor: 110 },
];

const sorting = [{ name: "lab_name", sortDirection: 0 as const }];

// The New Location form: only the name is required; a capacity can't be negative.
const formFields: FormField[] = [
  { name: "lab_name", required: true },
  { name: "lab_address" },
  { name: "lab_capacity", metadata: { MinValue: 0 } },
];

// A new location is in use straight away
const createValues = { lab_isactive: true };

export default function LocationsPage() {
  const styles = useStyles();
  const toast = useToast();
  const [dialogOpen, setDialogOpen] = useState(false);
  const [reloadKey, setReloadKey] = useState(0);

  return (
    <div className={styles.page}>
      <PageHeader
        icon={<LocationRegular />}
        title="Locations"
        subtitle="Warehouse locations"
      />

      <RecordGrid
        entityName="lab_warehouselocation"
        columns={columns}
        sorting={sorting}
        commands={[{ id: "new", label: "New Location", icon: "Add", onExecute: () => setDialogOpen(true) }]}
        reloadKey={reloadKey}
      />

      <RecordFormDialog
        open={dialogOpen}
        onOpenChange={setDialogOpen}
        title="Create New Location"
        entityName="lab_warehouselocation"
        fields={formFields}
        createValues={createValues}
        onCreated={() => {
          setReloadKey((key) => key + 1);
          toast.success("Location created successfully");
        }}
        onCreateFailed={(message) => toast.error("Failed to create location: " + message)}
      />
    </div>
  );
}
