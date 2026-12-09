#include "new_thread0.h"

void new_thread0_entry(void * pvParameters)
{
    FSP_PARAMETER_NOT_USED(pvParameters);
    while(1)
    {
        vTaskDelay(1);
    }
}
