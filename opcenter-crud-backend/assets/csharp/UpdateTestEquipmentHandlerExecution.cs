using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;

namespace Example.MasterData.EquipmentLibrary.MSModel.Commands
{
    public partial class UpdateTestEquipmentHandlerShell : ICommandHandler
    {
        private IUnifiedSdk platform;

        public Response Execute(IUnifiedSdk unifiedSdk, ICommand command)
        {
            platform = unifiedSdk;

            return UpdateTestEquipmentHandler((UpdateTestEquipment)command);
        }

        public global::System.Type GetCommandType()
        {
            return typeof(UpdateTestEquipment);
        }
    }
}
