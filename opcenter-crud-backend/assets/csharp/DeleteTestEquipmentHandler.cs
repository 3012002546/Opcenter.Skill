using System;
using System.Linq;
using Siemens.SimaticIT.Handler;
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;
using Siemens.SimaticIT.Unified.Common.Information;
using Example.MasterData.EquipmentLibrary.MSModel.DataModel;

namespace Example.MasterData.EquipmentLibrary.MSModel.Commands
{
    /// <summary>
    /// 停用设备并保留台账记录。
    /// </summary>
    [Handler(HandlerCategory.BasicMethod)]
    public partial class DeleteTestEquipmentHandlerShell
    {
        /// <summary>
        /// 通过版本校验后只更新启用标记，重复停用不再次写入。
        /// </summary>
        /// <param name="command">设备停用请求。</param>
        /// <returns>设备标识或业务错误。</returns>
        [HandlerEntryPoint]
        private DeleteTestEquipment.Response DeleteTestEquipmentHandler(DeleteTestEquipment command)
        {
            if (!EquipmentRules.Authenticated(platform))
            {
                return new DeleteTestEquipment.Response(new ExecutionError(EquipmentErrorCodes.LoginRequired, "请先登录。"));
            }

            if (command.Id == Guid.Empty)
            {
                return new DeleteTestEquipment.Response(new ExecutionError(EquipmentErrorCodes.MissingId, "请提供设备标识。"));
            }

            var equipmentId = command.Id;
            var entity = platform.Query<ITestEquipment>()
                .Where(x => x.Id == equipmentId)
                .SingleOrDefault();
            var existingError = EquipmentRules.CheckExisting(entity, command.ExpectedVersion, command.Reason);

            if (existingError != null)
            {
                return new DeleteTestEquipment.Response(existingError);
            }

            if (entity.IsEnabled)
            {
                entity.IsEnabled = false;
                platform.Submit(entity);
                EquipmentRules.TraceWrite(platform, "Disable", entity, entity.Code, entity.Status, command.Reason);
            }

            return new DeleteTestEquipment.Response() { Id = command.Id };
        }
    }
}
