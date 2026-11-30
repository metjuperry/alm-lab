import {
  Button,
  Dialog,
  DialogActions,
  DialogBody,
  DialogContent,
  DialogSurface,
  DialogTitle,
  DialogTrigger,
} from "@fluentui/react-components";
import { DismissRegular } from "@fluentui/react-icons";
import { RecordForm } from "@/components/RecordForm";
import { RecordFormFields, type FormField } from "@/components/RecordFormFields";
import { useEventEmitter, useForm, type ICodeAppStrategyParams } from "@talxis/base-controls";
import { useState } from "react";
import { useStyles } from "@/styles/RecordFormDialog.styles";

type RecordFormDialogProps = {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  title: string;
  /** The table the new record is for (registered in utils/Entities.ts). */
  entityName: string;
  /** Keep this array stable (define it at module level): the form is built from it once. */
  fields: FormField[];
  /** Starting values for the fields (see RecordForm's `defaults`). */
  defaults?: Record<string, unknown>;
  /** Values the record is created with besides the form's (see RecordForm's `createValues`). */
  createValues?: ICodeAppStrategyParams["createValues"];
  /** Runs once the record is created, with its id; the dialog closes. */
  onCreated?: (recordId: string) => void;
  /** A create the server refused, with its message; the dialog stays open with the entered values. */
  onCreateFailed?: (message: string) => void;
  /** For UI tests; every field also gets data-testid="field-<column name without publisher prefix>". */
  submitTestId?: string;
};

// A create dialog: Fluent Dialog around a base-controls Form (see RecordForm), laid out as a list
// of labelled fields. The fields' columns decide the validation; the Form applies it on submit and
// then live, and creates the record through the table's generated service.
export function RecordFormDialog({
  open,
  onOpenChange,
  title,
  entityName,
  fields,
  defaults,
  createValues,
  onCreated,
  onCreateFailed,
  submitTestId,
}: RecordFormDialogProps) {
  const styles = useStyles();

  return (
    <Dialog open={open} onOpenChange={(_, data) => onOpenChange(data.open)}>
      <DialogSurface>
        {/* The form renders a skeleton until it has loaded, with nothing focusable in it. Fluent
            moves focus into the dialog only if the surface holds a focusable element when it
            opens - without one, the page behind keeps the focus and fights the form for it. */}
        <DialogTrigger disableButtonEnhancement>
          <Button className={styles.close} appearance="subtle" aria-label="Close" icon={<DismissRegular />} />
        </DialogTrigger>
        <RecordForm
          entityName={entityName}
          fields={fields}
          defaults={defaults}
          createValues={createValues}
          onSaved={(recordId) => {
            onOpenChange(false);
            onCreated?.(recordId);
          }}
          onSaveFailed={onCreateFailed}
        >
          <DialogBody>
            <DialogTitle>{title}</DialogTitle>
            <DialogContent className={styles.form}>
              <RecordFormFields fields={fields} />
            </DialogContent>
            <DialogActions>
              <Button type="button" appearance="secondary" onClick={() => onOpenChange(false)}>
                Cancel
              </Button>
              <CreateButton testId={submitTestId} />
            </DialogActions>
          </DialogBody>
        </RecordForm>
      </DialogSurface>
    </Dialog>
  );
}


// Create, or Creating... while the form saves
function CreateButton({ testId }: { testId?: string }) {
  const form = useForm();
  const [saving, setSaving] = useState(false);
  useEventEmitter(form.events, "onBeforeSave", () => setSaving(true));
  useEventEmitter(form.events, "onAfterSave", () => setSaving(false));
  return (
    <Button type="submit" appearance="primary" disabled={saving} data-testid={testId}>
      {saving ? "Creating..." : "Create"}
    </Button>
  );
}
