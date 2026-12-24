"""QEMU disk identity helpers used by the device-manager test scripts"""

import datetime as dt


def _serial_probe(serial):
    return (
        "for serial_path in /sys/block/*/serial; do "
        '[ -r "$serial_path" ] || continue; '
        f'[ "$(cat "$serial_path")" = "{serial}" ] || continue; '
        'basename "$(dirname "$serial_path")"; exit 0; '
        "done; exit 1"
    )


def device_for_serial(machine, serial):
    name = machine.succeed(_serial_probe(serial)).strip()
    assert name.startswith("vd"), (
        f"serial {serial!r} resolved to unexpected block name {name!r}"
    )
    return f"/dev/{name}"


def wait_for_serial(machine, serial, timeout=dt.timedelta(seconds=30)):
    machine.wait_until_succeeds(_serial_probe(serial), timeout=timeout)
    return device_for_serial(machine, serial)


def wait_for_partition(machine, device, number=1, timeout=dt.timedelta(seconds=30)):
    name = device.rsplit("/", 1)[-1]
    partition = f"/dev/{name}{number}"
    sysfs_partition = f"/sys/class/block/{name}/{name}{number}"
    machine.wait_until_succeeds(
        f"test -b {partition} && test -e {sysfs_partition}", timeout=timeout
    )
    return partition


def hotplug_disk(machine, image, disk_id):
    node = f"finix-{disk_id}"
    machine.qmp_client.send(
        "blockdev-add",
        {
            "driver": "raw",
            "node-name": node,
            "file": {"driver": "file", "filename": str(image)},
        },
    )
    machine.qmp_client.send(
        "device_add",
        {"driver": "virtio-blk-pci", "drive": node, "id": disk_id, "serial": disk_id},
    )


def unplug_disk(machine, disk_id, timeout=dt.timedelta(seconds=30)):
    machine.qmp_client.send("device_del", {"id": disk_id})
    machine.wait_for_qmp_event(
        lambda event: event.get("event") == "DEVICE_DELETED"
        and event.get("data", {}).get("device") == disk_id,
        timeout=timeout,
    )
    machine.qmp_client.send("blockdev-del", {"node-name": f"finix-{disk_id}"})
