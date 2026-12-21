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
    public partial class VerifyStartedEquipmentHandlerShell
    {
        private const int MissingWorkOrder = -3102;
        private const int MissingEquipment = -3103;

        /// <summary>
        /// 示例规则：开工处理成功后，在当前事务内确认工单具有设备标识。
        /// </summary>
        /// <param name="command">原工单状态变更请求。</param>
        /// <param name="response">基础命令处理程序返回的响应。</param>
        /// <returns>保留原响应，或返回后置检查错误。</returns>
        [HandlerEntryPoint]
        private SetWorkOrderStatus.Response VerifyStartedEquipmentHandler(
            SetWorkOrderStatus command, SetWorkOrderStatus.Response response)
        {
            if (!response.Succeeded || command.Verb != "Start")
            {
                return response;
            }

            var orderId = command.Id;
            var order = platform.Query<IWorkOrder>()
                .Where(item => item.Id == orderId)
                .SingleOrDefault();
            if (order == null)
            {
                return new SetWorkOrderStatus.Response(new ExecutionError(MissingWorkOrder, "未找到开工工单。"));
            }

            if (string.IsNullOrWhiteSpace(order.EquipmentNId))
            {
                return new SetWorkOrderStatus.Response(new ExecutionError(MissingEquipment, "开工工单缺少设备标识。"));
            }

            return response;
        }
    }
}
