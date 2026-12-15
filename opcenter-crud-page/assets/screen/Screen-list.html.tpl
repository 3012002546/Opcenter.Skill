<div id="itemlist" class="content-area content-area-relative" style="height: calc(100% - 30px) !important">
    <sit-command-bar sit-type="action" sit-layout="vertical">
        <sit-command sit-icon="fa-edit"
                     sit-name="com.siemens.customcommand.edit"
                     sit-tooltip="{{'@@KEY@@.Edit' | translate}}"
                     ng-click="vm.editButtonHandler"
                     sit-label="{{'@@KEY@@.Edit' | translate}}"
                     ng-show="vm.isButtonVisible"></sit-command>
        <sit-command sit-icon="fa-list-alt"
                     sit-name="com.siemens.customcommand.select"
                     sit-tooltip="{{'@@KEY@@.View' | translate}}"
                     ng-click="vm.selectButtonHandler"
                     sit-label="{{'@@KEY@@.View' | translate}}"
                     ng-show="vm.isButtonVisible"></sit-command>
        <sit-command sit-icon="fa-ban"
                     sit-name="com.siemens.customcommand.delete"
                     sit-tooltip="{{'@@KEY@@.Delete' | translate}}"
                     ng-click="vm.deleteButtonHandler"
                     sit-label="{{'@@KEY@@.Delete' | translate}}"
                     ng-show="vm.canDelete"></sit-command>
        <sit-command sit-icon="fa-plus"
                     sit-name="com.siemens.customcommand.add"
                     sit-tooltip="{{'@@KEY@@.Add' | translate}}"
                     ng-click="vm.addButtonHandler"
                     sit-label="{{'@@KEY@@.Add' | translate}}"
                     sit-type="main"></sit-command>
    </sit-command-bar>
    <p ng-if="vm.error" role="alert" class="admonition admonition-warning">{{vm.error}}</p>
    <sit-item-collection-viewer sit-data="vm.viewerData" sit-options="vm.viewerOptions"></sit-item-collection-viewer>
</div>
