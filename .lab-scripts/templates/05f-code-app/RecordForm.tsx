import { useEffect, useMemo, useRef, type FormEvent, type ReactNode } from "react";
import { CodeAppStrategy, Form, useForm, type ICodeAppStrategyParams, type IOnSaveParams } from "@talxis/base-controls";
import type { FormField } from "@/components/RecordFormFields";

type RecordFormProps = {
  /** A table registered in utils/Entities.ts. */
  entityName: string;
  /** The form's fields; keep the array stable (define it at module level): the form is built from it. */
  fields: FormField[];
  /** The record to edit; without it the form starts a new record, created on the first save. */
  recordId?: string;
  /** Values a new record is created with besides the form's, e.g. the item a transaction is for. */
  createValues?: ICodeAppStrategyParams["createValues"];
  /** Starting values for a new record's fields. They count as entered by the user, so they are sent
   *  on save. Applied once each time the form loads. */
  defaults?: Record<string, unknown>;
  /** Changing it reloads the record, e.g. after something else changed it (dropping unsaved edits). */
  reloadKey?: unknown;
  /** Runs after a successful save, with the record's id (a new record's too). */
  onSaved?: (recordId: string) => void;
  /** A save the server refused, with its message; the form keeps the entered values. */
  onSaveFailed?: (message: string) => void;
  /** The form's layout (Form.Section/Column/Field/Cell/Control) and its buttons. */
  children: ReactNode;
};

// A TALXIS base-controls Form over one record of a warehouse table: CodeAppStrategy loads it through
// the table's generated service and saves the changed fields (a new record: every filled one) back
// through it. The columns come from the table's schema, so the Form validates their rules (required,
// ranges, lengths, number parsing) before a save; a field can tighten them (see FormField).
export function RecordForm({ entityName, fields, recordId, createValues, defaults, reloadKey, onSaved, onSaveFailed, children }: RecordFormProps) {
  // The strategy is built once per record; it must still report to the latest handlers
  const handlersRef = useRef({ onSaved, onSaveFailed, createValues });
  handlersRef.current = { onSaved, onSaveFailed, createValues };

  const strategy = useMemo(() => {
    const strategy = new CodeAppStrategy({
      entityName,
      recordId,
      columns: fields.map((field) => ({
        name: field.name,
        ...(field.label ? { displayName: field.label } : {}),
        ...(field.metadata ? { metadata: field.metadata } : {}),
      })),
      createValues: () => {
        const values = handlersRef.current.createValues;
        return typeof values === "function" ? values() : values ?? {};
      },
    });
    const save = strategy.onSave.bind(strategy);
    strategy.onSave = async (params: IOnSaveParams) => {
      const result = await save(params);
      if (result.success) {
        handlersRef.current.onSaved?.(strategy.getRecordId() ?? params.recordId);
      } else {
        handlersRef.current.onSaveFailed?.(result.errors?.[0]?.message ?? "The record wasn't saved.");
      }
      return result;
    };
    return strategy;
    // reloadKey only makes a new strategy, which the Form loads again
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [entityName, recordId, fields, reloadKey]);

  return (
    <Form.Root strategy={strategy}>
      <FormBody defaults={defaults}>{children}</FormBody>
    </Form.Root>
  );
}

// Enter submits like a native form; everything goes through the form's own save (validation first).
function FormBody({ children, defaults }: { children: ReactNode; defaults?: Record<string, unknown> }) {
  const form = useForm();

  // Entered through the fields, not loaded with the record, so they are dirty and saved
  useEffect(() => {
    for (const [name, value] of Object.entries(defaults ?? {})) {
      if (value !== undefined && value !== "") form.getField(name).setValue(value);
    }
    // once per load: this component is remounted whenever the form reloads
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const onSubmit = (e: FormEvent) => {
    e.preventDefault();
    // The text controls only report their value on blur and Enter doesn't blur: commit the field
    // being typed in, give the form a tick to take the value, then save
    (document.activeElement as HTMLElement | null)?.blur?.();
    setTimeout(() => void form.save(), 0);
  };

  return <form onSubmit={onSubmit}>{children}</form>;
}
