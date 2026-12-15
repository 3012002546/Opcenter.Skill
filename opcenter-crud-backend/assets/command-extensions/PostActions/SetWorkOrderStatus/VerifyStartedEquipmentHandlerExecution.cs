using Siemens.SimaticIT.Handler;
using Siemens.SimaticIT.OperationalData.UDM_OP.OPModel.Commands;
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;

namespace Example.OperationalData.OrderRules.OPModel.Commands
{
    [HandlerExecution("Example.OperationalData.OrderRules.OPModel.Commands.VerifyStartedEquipment", HandlerExecutionCategory.PostCommand)]
    public partial class VerifyStartedEquipmentHandlerShell : IPostCommandHandler
    {
        private IUnifiedSdk platform;

        public Response Execute(IUnifiedSdk unifiedSdk, ICommand command, Response response)
        {
            platform = unifiedSdk;

            return VerifyStartedEquipmentHandler((SetWorkOrderStatus)command, (SetWorkOrderStatus.Response)response);
        }

        public System.Type GetBaseCommandType()
        {
            return typeof(SetWorkOrderStatus);
        }
    }
}
