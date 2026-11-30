import { useQueryClient } from "@tanstack/react-query";
import type { __PASCAL___warehouseitems } from "@/generated/models/__PASCAL___warehouseitemsModel";
import type { __PASCAL___warehouselocations } from "@/generated/models/__PASCAL___warehouselocationsModel";
import { LOCATIONS_KEY, PICK_ITEMS_KEY, toPickItems, type PickItem } from "@/hooks/UsePickItems";

// A just-created item as the quick-action screens list it: the item lists are read again, so the
// other screens show it too, and the new one is taken from them by its id.
export function useFindCreatedItem() {
  const queryClient = useQueryClient();

  return async (id: string): Promise<PickItem> => {
    await queryClient.refetchQueries({ queryKey: PICK_ITEMS_KEY });
    const items = queryClient.getQueryData<__PASCAL___warehouseitems[]>(PICK_ITEMS_KEY) ?? [];
    const locations = queryClient.getQueryData<__PASCAL___warehouselocations[]>(LOCATIONS_KEY) ?? [];
    const created = toPickItems(items, locations).find((item) => item.id === id);
    if (!created) throw new Error("The item was created but could not be found again - search for it.");

    void queryClient.invalidateQueries({ queryKey: ["warehouseItems"] });
    return created;
  };
}
