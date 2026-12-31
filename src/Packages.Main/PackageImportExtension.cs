using System;
using System.Collections.Generic;
using System.ComponentModel.Composition;
using System.IO;
using System.Linq;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using Microsoft.Xrm.Tooling.PackageDeployment.CrmPackageExtentionBase;

namespace Packages.Main
{
    /// <summary>
    /// Import package starter frame.
    /// </summary>
    [Export(typeof(IImportExtensions))]
    public class PackageImportExtension : ImportExtension
    {
        private DeploymentSettings _deploymentSettings;

        #region Metadata

        /// <summary>
        /// Folder name where package assets are located in the final output package zip.
        /// </summary>
        public override string GetImportPackageDataFolderName => "PkgAssets";

        /// <summary>
        /// Name of the Import Package to Use
        /// </summary>
        /// <param name="plural">if true, return plural version</param>
        public override string GetNameOfImport(bool plural) => "Packages.Main";

        /// <summary>
        /// Long name of the Import Package.
        /// </summary>
        public override string GetLongNameOfImport => "Packages.Main";

        /// <summary>
        /// Description of the package, used in the package selection UI
        /// </summary>
        public override string GetImportPackageDescriptionText => "Packages.Main";

        #endregion

        /// <summary>
        /// Called to Initialize any functions in the Custom Extension.
        /// </summary>
        /// <see cref="ImportExtension.InitializeCustomExtension"/>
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

        /// <summary>
        /// Called before the Main Import process begins, after solutions and data.
        /// </summary>
        /// <see cref="ImportExtension.BeforeImportStage"/>
        /// <returns></returns>
        public override bool BeforeImportStage()
        {
            return true;
        }

        /// <summary>
        /// Raised before the named solution is imported to allow for any configuration settings to be made to the import process
        /// </summary>
        /// <see cref="ImportExtension.PreSolutionImport"/>
        /// <param name="solutionName">name of the solution about to be imported</param>
        /// <param name="solutionOverwriteUnmanagedCustomizations">Value of this field from the solution configuration entry</param>
        /// <param name="solutionPublishWorkflowsAndActivatePlugins">Value of this field from the solution configuration entry</param>
        /// <param name="overwriteUnmanagedCustomizations">If set to true, imports the Solution with Override Customizations enabled</param>
        /// <param name="publishWorkflowsAndActivatePlugins">If set to true, attempts to auto publish workflows and activities as part of solution deployment</param>
        public override void PreSolutionImport(string solutionName, bool solutionOverwriteUnmanagedCustomizations, bool solutionPublishWorkflowsAndActivatePlugins, out bool overwriteUnmanagedCustomizations, out bool publishWorkflowsAndActivatePlugins)
        {
            base.PreSolutionImport(solutionName, solutionOverwriteUnmanagedCustomizations, solutionPublishWorkflowsAndActivatePlugins, out overwriteUnmanagedCustomizations, out publishWorkflowsAndActivatePlugins);
        }

        /// <summary>
        /// Called during a solution upgrade when both solutions, old and new, are present in the system.
        /// This function can be used to provide a means to do data transformation or upgrade while a solution update is occurring.
        /// </summary>
        /// <see cref="ImportExtension.RunSolutionUpgradeMigrationStep"/>
        /// <param name="solutionName">Name of the solution</param>
        /// <param name="oldVersion">version number of the old solution</param>
        /// <param name="newVersion">Version number of the new solution</param>
        /// <param name="oldSolutionId">Solution ID of the old solution</param>
        /// <param name="newSolutionId">Solution ID of the new solution</param>
        public override void RunSolutionUpgradeMigrationStep(string solutionName, string oldVersion, string newVersion, Guid oldSolutionId, Guid newSolutionId)
        {
            base.RunSolutionUpgradeMigrationStep(solutionName, oldVersion, newVersion, oldSolutionId, newSolutionId);
        }

        /// <summary>
        /// Called After all Import steps are complete, allowing for final customizations or tweaking of the instance.
        /// </summary>
        /// <see cref="ImportExtension.AfterPrimaryImport"/>
        /// <returns></returns>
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
    }
}
