import { RecordFormDialog } from "@/components/RecordFormDialog";
import type { FormField } from "@/components/RecordFormFields";
import { useFindCreatedItem } from "@/hooks/UseCreateItem";
import type { PickItem } from "@/hooks/UsePickItems";
import { useToast } from "@/hooks/use-toast";
import { errorText } from "@/utils/StockTransactions";
import type { BarcodeProduct } from "@/utils/BarcodeLookup";

// A new item's fields: what it is (name, SKU, category) is required, where it lives and its barcode
// are not. A scanned barcode and a name from a catalog arrive as starting values.
const fields: FormField[] = [
  { name: "lab_name", required: true },
  { name: "lab_sku", required: true },
  { name: "lab_category", required: true },
  { name: "lab_locationid" },
  { name: "lab_barcode" },
];

type NewItemDialogProps = {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** Starting values: the scanned barcode, a name typed in the search or found in a catalog. */
  defaults?: { name?: string; barcode?: string };
  /** Present when a catalog knows the barcode: links the new item to its catalog record. */
  product?: BarcodeProduct | null;
  onCreated: (item: PickItem) => void;
};

// Creates a warehouse item from the Receive screen, then hands it back to carry on receiving it. The
// item starts at 0 on hand: the Inbound transaction that follows books the received quantity.
export function NewItemDialog({ open, onOpenChange, defaults, product, onCreated }: NewItemDialogProps) {
  const findCreatedItem = useFindCreatedItem();
  const toast = useToast();

  return (
    <RecordFormDialog
      open={open}
      onOpenChange={onOpenChange}
      title="New item"
      entityName="lab_warehouseitem"
      fields={fields}
      defaults={{ lab_name: defaults?.name, lab_barcode: defaults?.barcode }}
      createValues={async () => {
        // From a catalog lookup: the catalog record the new item is linked to
        const productId = await product?.ensureProductId?.();
        return { lab_availablequantity: 0, ...(productId ? { lab_productid: productId } : {}) };
      }}
      onCreated={async (id) => {
        try {
          onCreated(await findCreatedItem(id));
        } catch (error) {
          toast.error(errorText(error));
        }
      }}
      onCreateFailed={(message) => toast.error("Failed to create item: " + message)}
    />
  );
}
