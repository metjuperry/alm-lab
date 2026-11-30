import type { ICodeAppDataSource } from "@talxis/client-libraries";
import { __PASCAL___warehouseitemsService } from "@/generated/services/__PASCAL___warehouseitemsService";
import { __PASCAL___warehouselocationsService } from "@/generated/services/__PASCAL___warehouselocationsService";
import { __PASCAL___warehousetransactionsService } from "@/generated/services/__PASCAL___warehousetransactionsService";
import warehouseItemsSchema from "../../.power/schemas/dataverse/warehouseitems.Schema.json";
import warehouseLocationsSchema from "../../.power/schemas/dataverse/warehouselocations.Schema.json";
import warehouseTransactionsSchema from "../../.power/schemas/dataverse/warehousetransactions.Schema.json";

// The warehouse tables as TALXIS base controls work with them (handed to CodeAppProvider in
// pcf-provider.tsx): each table's generated service and its schema. Grids, forms and lookups read and
// write through the services; columns, labels, choices and lookup targets come from the schemas.
export const warehouseDataSources: ICodeAppDataSource[] = [
  { service: __PASCAL___warehouseitemsService, schema: warehouseItemsSchema },
  { service: __PASCAL___warehouselocationsService, schema: warehouseLocationsSchema },
  { service: __PASCAL___warehousetransactionsService, schema: warehouseTransactionsSchema },
];

// The app's page for one record, by table: opening a record (a grid link, a phone card) goes there.
// Tables without one show no links.
const recordPages: Record<string, (id: string) => string> = {
  __PREFIX___warehouseitem: (id) => `/items/${id}`,
};

let navigate: ((path: string) => void) | undefined;

/** Called by the router, so opening a record navigates in-app instead of reloading the page. */
export function setHostNavigate(fn: (path: string) => void) {
  navigate = fn;
}

/** Opens a record on its page; a record without one (e.g. a location in a lookup) stays where it is. */
export function openRecordPage(entityName: string | undefined, id: string | undefined) {
  const path = entityName && id ? recordPages[entityName]?.(id) : undefined;
  if (path && navigate) navigate(path);
}

export function hasRecordPage(entityName: string): boolean {
  return entityName in recordPages;
}
