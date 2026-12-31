        public override void InitializeCustomExtension()
        {
            // txc env pkg import ... --settings "DeploymentSettings=<environment>"
            object environment = null;
            RuntimeSettings?.TryGetValue("DeploymentSettings", out environment);
            if (string.IsNullOrWhiteSpace(environment as string))
            {
                PackageLog.Log("No DeploymentSettings runtime setting: connections and environment variables are left as they are.");
                return;
            }

            var assetsFolder = Path.Combine(CurrentPackageLocation, GetImportPackageDataFolderName);
            var settings = DeploymentSettings.Load(assetsFolder, (string)environment);
            settings.FillInPassedValues(message => PackageLog.Log(message));
            settings.ResolveConnectorIds(FindConnectorId);
            settings.PrepareFlows(assetsFolder);
            Connections.CreateMissing(CrmSvc, settings.ConnectionReferences, message => PackageLog.Log(message));
            settings.AddTo(RuntimeSettings);
            _deploymentSettings = settings;
            PackageLog.Log($"Using the '{environment}' deployment settings for: {string.Join(", ", settings.Solutions)}");
        }

        /// <summary>
        /// Package Deployer skips a solution whose version is already installed, and its deployment
        /// settings with it. Import it anyway when it has settings, so changed values always land.
        /// </summary>
        /// <see cref="ImportExtension.OverrideSolutionImportDecision"/>
        public override UserRequestedImportAction OverrideSolutionImportDecision(string solutionUniqueName, Version organizationVersion, Version packageSolutionVersion, Version inboundSolutionVersion, Version deployedSolutionVersion, ImportAction systemSelectedImportAction)
        {
            return systemSelectedImportAction == ImportAction.SkipSameVersion && _deploymentSettings?.Covers(solutionUniqueName) == true
                ? UserRequestedImportAction.ForceUpdate
                : base.OverrideSolutionImportDecision(solutionUniqueName, organizationVersion, packageSolutionVersion, inboundSolutionVersion, deployedSolutionVersion, systemSelectedImportAction);
        }

        private string FindConnectorId(string name)
        {
            var query = new QueryExpression("connector") { ColumnSet = new ColumnSet("connectorinternalid") };
            query.Criteria.AddCondition("name", ConditionOperator.Equal, name);
            return CrmSvc.RetrieveMultiple(query).Entities.FirstOrDefault()?.GetAttributeValue<string>("connectorinternalid");
        }
