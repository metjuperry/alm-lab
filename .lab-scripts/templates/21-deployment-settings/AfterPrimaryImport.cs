        public override bool AfterPrimaryImport()
        {
            // An import leaves a flow that is already there in the state it finds it. One that was first
            // deployed without connections is off, and would stay off now that it has them.
            var failures = new List<string>();
            foreach (var flow in _deploymentSettings?.ActiveFlows ?? Enumerable.Empty<KeyValuePair<Guid, string>>())
            {
                try
                {
                    var state = CrmSvc.Retrieve("workflow", flow.Key, new ColumnSet("statecode")).GetAttributeValue<OptionSetValue>("statecode");
                    if (state.Value == 1) { continue; }

                    CrmSvc.Update(new Entity("workflow", flow.Key)
                    {
                        ["statecode"] = new OptionSetValue(1),
                        ["statuscode"] = new OptionSetValue(2)
                    });
                    PackageLog.Log($"Turned on the flow {flow.Value}.");
                }
                catch (Exception e)
                {
                    failures.Add($"{flow.Value}: {e.Message}");
                }
            }

            if (failures.Count > 0)
            {
                throw new InvalidOperationException("Could not turn on every flow. " + string.Join("; ", failures));
            }
            return true;
        }
