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
    /// 更新设备台账。
    /// </summary>
    [Handler(HandlerCategory.BasicMethod)]
    public partial class UpdateTestEquipmentHandlerShell
    {
        /// <summary>
        /// 检查当前版本后全量替换业务字段，记录修改前的编码和状态。
        /// </summary>
        /// <param name="command">设备修改请求。</param>
        /// <returns>设备标识或业务错误。</returns>
        [HandlerEntryPoint]
        private UpdateTestEquipment.Response UpdateTestEquipmentHandler(UpdateTestEquipment command)
        {
            if (!EquipmentRules.Authenticated(platform))
            {
                return new UpdateTestEquipment.Response(new ExecutionError(EquipmentErrorCodes.LoginRequired, "请先登录。"));
            }

            if (command.Id == Guid.Empty)
            {
                return new UpdateTestEquipment.Response(new ExecutionError(EquipmentErrorCodes.MissingId, "请提供设备标识。"));
            }

            var entity = platform.Query<ITestEquipment>().FirstOrDefault(x => x.Id == command.Id);
            var existingError = EquipmentRules.CheckExisting(entity, command.ExpectedVersion, command.Reason);

            if (existingError != null)
            {
                return new UpdateTestEquipment.Response(existingError);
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
                IsEnabled = command.IsEnabled,
                Remark = command.Remark
            };

            var error = EquipmentRules.Validate(row, command.Reason);

            if (error != null)
            {
                return new UpdateTestEquipment.Response(error);
            }

            if (platform.Query<ITestEquipment>().Any(x => x.Code == row.Code && x.Id != command.Id))
            {
                return new UpdateTestEquipment.Response(new ExecutionError(EquipmentErrorCodes.DuplicateCode, "设备编码已存在。"));
            }

            var previousCode = entity.Code;
            var previousStatus = entity.Status;
            EquipmentRules.Apply(entity, row);
            platform.Submit(entity);
            EquipmentRules.TraceWrite(platform, "Update", entity, previousCode, previousStatus, command.Reason);
            return new UpdateTestEquipment.Response() { Id = entity.Id };
        }
    }
}
