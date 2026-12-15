using Siemens.SimaticIT.Handler;
using Siemens.SimaticIT.OperationalData.UDM_OP.OPModel.Commands;
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;

namespace Example.OperationalData.OrderRules.OPModel.Commands
{
    [HandlerExecution("Example.OperationalData.OrderRules.OPModel.Commands.CheckStartOperations", HandlerExecutionCategory.PreCheck)]
    public partial class CheckStartOperationsHandlerShell : IPreCheckHandler
    {
        private IUnifiedSdkPreCheck platform;

        public Response Execute(IUnifiedSdkPreCheck unifiedSdk, ICommand command)
        {
            platform = unifiedSdk;

            return CheckStartOperationsHandler((SetWorkOrderStatus)command);
        }

        public System.Type GetBaseCommandType()
        {
            return typeof(SetWorkOrderStatus);
        }
    }
}
