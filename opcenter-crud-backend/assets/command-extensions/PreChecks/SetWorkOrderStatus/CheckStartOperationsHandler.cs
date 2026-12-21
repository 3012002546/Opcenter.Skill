using System.Linq;
using Siemens.SimaticIT.Handler;
using Siemens.SimaticIT.OperationalData.UDM_OP.OPModel.Commands;
using Siemens.SimaticIT.OperationalData.UDM_OP.OPModel.DataModel;
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;
using Siemens.SimaticIT.Unified.Common.Information;

namespace Example.OperationalData.OrderRules.OPModel.Commands
{
    [Handler(HandlerCategory.BasicMethod)]
    public partial class CheckStartOperationsHandlerShell
    {
        private const int MissingOperations = -3101;

        /// <summary>
        /// 示例规则：仅对开工请求检查是否已有工序。
        /// </summary>
        /// <param name="command">原工单状态变更请求。</param>
        /// <returns>通过，或返回阻止开工的原因。</returns>
        [HandlerEntryPoint]
        private PreCheckResponse CheckStartOperationsHandler(SetWorkOrderStatus command)
        {
            if (command.Verb != "Start")
            {
                return new PreCheckResponse();
            }

            var orderId = command.Id;
            var hasOperations = platform.Query<IWorkOrderOperation>()
                .Any(operation => operation.WorkOrder_Id == orderId);
            if (!hasOperations)
            {
                return new PreCheckResponse(new ExecutionError(MissingOperations, "工单尚无工序，无法开工。"));
            }

            return new PreCheckResponse();
        }
    }
}
