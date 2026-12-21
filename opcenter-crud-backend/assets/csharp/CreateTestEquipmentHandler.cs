using System;
using System.Linq;
using Siemens.SimaticIT.Handler;
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;
using Siemens.SimaticIT.Unified.Common.Information;
using Example.MasterData.EquipmentLibrary.MSModel.DataModel;
using Example.MasterData.EquipmentLibrary.MSModel.Types;

namespace Example.MasterData.EquipmentLibrary.MSModel.Commands
{
    /// <summary>
    /// 新增设备台账。
    /// </summary>
    [Handler(HandlerCategory.BasicMethod)]
    public partial class CreateTestEquipmentHandlerShell
    {
        /// <summary>
        /// 校验业务字段和编码唯一性，未指定启用标记时默认启用。
        /// </summary>
        /// <param name="command">设备新增请求。</param>
        /// <returns>设备标识或业务错误。</returns>
        [HandlerEntryPoint]
        private CreateTestEquipment.Response CreateTestEquipmentHandler(CreateTestEquipment command)
        {
            if (!EquipmentRules.Authenticated(platform))
            {
                return new CreateTestEquipment.Response(new ExecutionError(EquipmentErrorCodes.LoginRequired, "请先登录。"));
            }

            TestEquipmentRow row = new TestEquipmentRow()
            {
                Code = command.Code,
                Name = command.Name,
                Category = command.Category,
                Model = command.Model,
                Manufacturer = command.Manufacturer,
                Location = command.Location,
                PurchasePrice = command.PurchasePrice,
                PurchaseDate = command.PurchaseDate,
                MaintenanceInterval = command.MaintenanceInterval,
                LastMaintenanceTime = command.LastMaintenanceTime,
                Status = command.Status,
                IsEnabled = command.IsEnabled ?? true,
                Remark = command.Remark
            };

            var error = EquipmentRules.Validate(row, command.Reason);

            if (error != null)
            {
                return new CreateTestEquipment.Response(error);
            }

            var code = row.Code;
            if (platform.Query<ITestEquipment>().Any(x => x.Code == code))
            {
                return new CreateTestEquipment.Response(new ExecutionError(EquipmentErrorCodes.DuplicateCode, "设备编码已存在。"));
            }

            ITestEquipment entity = platform.Create<ITestEquipment>();
            EquipmentRules.Apply(entity, row);
            platform.Submit(entity);
            EquipmentRules.TraceWrite(platform, "Create", entity, null, null, command.Reason);
            return new CreateTestEquipment.Response() { Id = entity.Id };
        }
    }
}
